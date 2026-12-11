
# frozen_string_literal: true

module Orders
  class Pay
    PAYABLE = %w[pending payment_failed].freeze

    def self.call(order_id, **opts)
      new(**opts).call(order_id)
    end

    def initialize(
      gateway: Payments::SinatraGateway.new,
      logger: Rails.logger
    )
      @gateway = gateway
      @logger = logger
    end

    def call(order_id)
      # Phase 1: Validate and lock Order
      order, error = begin_payment(order_id)

      return Result.failure(error, order: order) if error

      # Phase 2: Request payment from Sinatra
      begin
        charge = @gateway.charge(
          order_id: order.id,
          amount: order.total,
          idempotency_key: "order-#{order.id}"
        )
      rescue Payments::GatewayTimeout => e
        # Timeout does not mean payment failed.
        # Keep payment_pending for reconciliation.
        log(
          "payment.timeout",
          order_id: order.id,
          error: e.message
        )

        return Result.failure(:gateway_error, order: order)
      rescue StandardError => e
        log(
          "payment.gateway_error",
          order_id: order.id,
          error: "#{e.class}: #{e.message}"
        )

        return Result.failure(:gateway_error, order: order)
      end

      # Phase 3: Handle gateway initialization response.
      # The final payment result is handled by webhook.
      case charge.status
      when "pending"
        log("payment.pending", order_id: order.id)

        Result.success(order)

      when "paid"
        # Do not update Order here.
        # Wait for the verified webhook.
        log("payment.awaiting_webhook", order_id: order.id)

        Result.success(order)

      when "failed"
        # Do not update Order here.
        # Let the verified webhook determine the final status.
        log("payment.awaiting_failure_webhook", order_id: order.id)

        Result.success(order)

      else
        log(
          "payment.unknown_status",
          order_id: order.id,
          status: charge.status
        )

        Result.failure(:gateway_error, order: order)
      end
    end

    private

    def begin_payment(order_id)
      Order.transaction do
        order = Order.lock.find(order_id)

        next [order, :already_paid] if order.status == "paid"

        next [order, :payment_in_progress] if order.status == "payment_pending"

        next [order, :invalid_status] unless PAYABLE.include?(order.status)

        next [order, :nothing_to_pay] unless order.total.positive?

        order.update!(status: "payment_pending")

        [order, nil]
      end
    rescue ActiveRecord::RecordNotFound
      [nil, :not_found]
    end

    def log(event, **fields)
      @logger.info(
        { event: event }.merge(fields).to_json
      )
    end
  end
end
