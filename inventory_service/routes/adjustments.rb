class InventoryApp
  # GET /adjustments/new
  get "/adjustments/new" do
    @items = Item.active.order(:sku).to_a
    @locations = @warehouse ? @warehouse.locations.order(:code).to_a : []
    @recent = StockMovement.where(movement_type: %w[damage quarantine]).order(created_at: :desc).limit(20).to_a
    erb :"adjustments/new"
  end

  # POST /adjustments
  post "/adjustments" do
    verify_csrf!
    begin
      Inventory::Adjust.new(
        item_id: params[:item_id],
        location_id: params[:location_id],
        stock_status: params[:stock_status].presence || "available",
        delta: params[:delta].to_i,
        reason: params[:reason],
        user: params[:user].presence || "supervisor"
      ).call
      flash_now :notice, "Balance adjusted"
    rescue Inventory::Adjust::Error => e
      flash_now :error, e.message
    rescue ActiveRecord::StaleObjectError
      flash_now :error, "Balance changed. Please retry."
    end
    redirect "/adjustments/new"
  end
end