class InventoryApp
  # GET /stock — read-only stock view
  get "/stock" do
    @q = params[:q].to_s.strip
    scope = InventoryBalance.includes(:item, :location).order("items.sku", "locations.code")
    if @q.present?
      scope = scope.joins(:item, :location)
        .where("items.sku ILIKE ? OR items.name ILIKE ? OR locations.code ILIKE ?",
               "%#{@q}%", "%#{@q}%", "%#{@q}%")
    end
    scope = scope.where("inventory_balances.quantity > 0")
    @balances = scope.limit(300).to_a
    @movements = StockMovement.includes(:item, :from_location, :to_location)
      .order(created_at: :desc).limit(50).to_a
    erb :"stock/index"
  end

  get "/stock/warehouse" do
    erb :"stock/warehouse", :layout => false
  end

  get "/stock/warehouse/:id/layout.json" do
    content_type :json
    warehouse = Warehouse.find(params[:id])

    locations = warehouse.locations
                          .includes(inventory_balances: :item)
                          .order(:code)
                          .map do |location|
      available_balances = location.inventory_balances.select do |balance|
        balance.stock_status == "available"
      end

      items = available_balances
        .group_by(&:item_id)
        .map do |_item_id, balances|
          item = balances.first.item

          {
            sku: item.sku,
            name: item.name,
            qty: balances.sum(&:quantity)
          }
        end

      result = {
        id: location.code,
        type: location.location_type,
        x: location.x,
        z: location.z,
        w: location.w,
        d: location.d,
        rack: location.rack,
        level: location.level,
        label: location.label,
        items: items
      }

      result.reject { |key, value| key != :items && value.nil? }
    end

    { locations: locations }.to_json
  end
end