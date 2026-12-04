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
end