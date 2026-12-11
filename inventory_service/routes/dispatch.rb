class InventoryApp
  # GET /dispatch — handover scan page
  get "/dispatch" do
    @scope = params[:scope].presence || "ready"
    base = FulfillmentOrder.where.not(shipment_ref: nil).includes(:warehouse)
    @orders = case @scope
              when "ready"   then base.where(status: "ready_to_ship").order(:packed_at)
              when "shipped" then base.where(status: "shipped").order(shipped_at: :desc)
              else base
              end.limit(100).to_a
    erb :"dispatch/index"
  end

  # POST /dispatch/confirm — record handover scan (tracking only)
  post "/dispatch/confirm" do
    verify_csrf!
    order = FulfillmentOrder.find_by(shipment_ref: params[:shipment_ref])
    if order
      ActiveRecord::Base.transaction do
        order.mark_shipped!
        order.fulfillment_lines.find_each do |line|
          mark_allocate_shipped!(line)
        end
      end
      flash_now :notice, "Handover confirmed for order #{order.order_id} (#{order.shipment_ref})"
    else
      flash_now :error, "No fulfillment order matches shipment_ref #{params[:shipment_ref]}"
    end
    redirect "/dispatch"
  end

  private

  def mark_allocate_shipped!(line)
    allocated = Allocation.find_by(fulfillment_line_id: line.id)
    allocated.mark_shipped!
    logger.info "[inventory] marked allocate shipped: #{allocated.id}"    
  end
end
