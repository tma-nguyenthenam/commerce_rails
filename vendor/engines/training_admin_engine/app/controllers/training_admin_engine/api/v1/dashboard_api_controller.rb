module TrainingAdminEngine
  module Api
    module V1
      class DashboardApiController < ActionController::API
        def stats
          current   = period_range(0)
          previous  = period_range(1)

          logger.info "Get dashboard stats..."
          logger.info current

          revenue_now  = Order.where(created_at: current).sum(:total)
          revenue_prev = Order.where(created_at: previous).sum(:total)

          orders_now  = Order.where(created_at: current).count
          orders_prev = Order.where(created_at: previous).count

          customers_now  = User.where(created_at: current).count
          customers_prev = User.where(created_at: previous).count

          # refunds_now  = Refund.where(created_at: current).sum(:amount)
          # refunds_prev = Refund.where(created_at: previous).sum(:amount)

          render json: {
            stats: [
              build_stat("Total Revenue", revenue_now, revenue_prev, format: :currency),
              build_stat("Orders",        orders_now,  orders_prev,  format: :number),
              build_stat("Customers",     customers_now, customers_prev, format: :number),
              # build_stat("Refunds",       refunds_now, refunds_prev, format: :currency, invert_trend: true)
            ]
          }
        end

        def orders
          orders = Order
                     .includes(:user, items: :product)
                     .order(id: :desc)
                     .limit(100)
        
          rows = orders.flat_map { |order| flatten_order(order) }
        
          render json: { rows: rows }
        end
          
        def total_orders_by_month
          current     = period_range(0)
          orders_now  = Order.where(created_at: current).count

          render json: {total_orders: orders_now }
        end

        def revenue_by_month
          start_date = Date.current.beginning_of_month - 11.months
          end_date   = start_date + 12.months
      
          revenue_by_month = OrderItem
            .joins(:order)
            .where(orders: { status: "paid", created_at: start_date...end_date })
            .group(Arel.sql("DATE_TRUNC('month', orders.created_at)::date"))
            .sum(Arel.sql("order_items.quantity * order_items.unit_price"))
      
          revenue_by_month.transform_keys!(&:to_date)
      
          months = 12.times.map do |i|
            month = start_date + i.months
            revenue = revenue_by_month.fetch(month, 0)
      
            [month.strftime("%b"), revenue.to_f.round(2)]
          end
      
          render json: { months: months }
        end

        def category_order_percentages
          date_range = 30.days.ago..Time.current
      
          counts_by_category_id = Order
            .where(created_at: date_range)
            .left_joins(items: { product: :category })
            .where.not(items: { id: nil })
            .group("categories.id")
            .count("DISTINCT orders.id")
      
          total_orders = Order
            .where(created_at: date_range)
            .joins(:items)
            .distinct
            .count(:id)
      
          categories = Category.order(:name).map do |category|
            count = counts_by_category_id.fetch(category.id, 0)
      
            {
              category: category.name,
              orders: count,
              percent: total_orders.zero? ? 0 : (count * 100.0 / total_orders).round(2)
            }
          end
      
          other_count = counts_by_category_id.fetch(nil, 0)
      
          categories << {
            category: "Other",
            orders: other_count,
            percent: total_orders.zero? ? 0 : (other_count * 100.0 / total_orders).round(2)
          }
      
          render json: {
            total_orders: total_orders,
            categories: categories
          }
        end

        def products
          products = Product.all
          render json: { products: products }
        end

        def categories
          categories = Category.all
          render json: { categories: categories }
        end

        private

        PERIOD_DAYS = 30

        # 0 = current period, 1 = previous period
        def period_range(offset = 0)
          now          = Time.zone.now
          period_end   = now - offset * PERIOD_DAYS.days
          period_start = period_end - PERIOD_DAYS.days
        
          period_start..period_end   # half-open: start inclusive, end exclusive
        end

        def build_stat(label, current, previous, format:, invert_trend: false)
          change = previous.zero? ? 0.0 : ((current - previous) / previous.to_f * 100).round(1)

          # For refunds, a decrease is good — so flip the visual direction
          direction = change >= 0 ? "up" : "down"
          direction = direction == "up" ? "down" : "up" if invert_trend

          {
            label:     label,
            value:     format_value(current, format),
            raw_value: current,
            change:    change.abs,
            direction: direction,
            period:    "30d"
          }
        end

        def format_value(value, format)
          case format
          when :currency then ActionController::Base.helpers.number_to_currency(
            value,
            unit: "₫",
            delimiter: ".",
            separator: ",",
            precision: 0,
            format: "%n %u"
          )
          when :number   then ActionController::Base.helpers.number_with_delimiter(value)
          end
        end

        def flatten_order(order)
          # Handle orders with zero items gracefully — still show the order
          return [order_row(order)] if order.items.empty?
        
          order.items.map do |item|
            order_row(order).merge(
              product_id:   item.product_id,
              product_name: item.product&.name,
              quantity:     item.quantity,
              unit_price:   item.unit_price,
              line_total:   item.quantity * item.unit_price
            )
          end
        end
        
        def order_row(order)
          {
            order_id:      order.id,
            order_status:  order.status,
            order_total:   ActionController::Base.helpers.number_to_currency(
              order.total,
              unit: "₫",
              delimiter: ".",
              separator: ",",
              precision: 0,
              format: "%n %u"
            ),
            created_at:    order.created_at.strftime("%d %b %Y %H:%M"),
            customer_id:   order.user_id,
            customer_name: order.user&.name || "Deleted customer"
          }
        end
      end
    end
  end
end