class InventoryApp
  # GET /putaway — scan bin, scan item
  get "/putaway" do
    @bins = @warehouse ? @warehouse.locations.where(location_type: "bin", status: "active").order(:code).to_a : []
    @quarantine = @warehouse ? @warehouse.locations.where(location_type: "quarantine", status: "active").order(:code).to_a : []
    @dock_balances = @warehouse ? @warehouse.locations
      .where(location_type: "receiving_dock")
      .joins(:inventory_balances)
      .where("inventory_balances.quantity > 0")
      .includes(inventory_balances: :item)
      .to_a : []
    erb :"putaway/index"
  end

  # POST /putaway — move stock
  post "/putaway" do
    verify_csrf!
    begin
      movement = Inventory::Putaway.new(
        balance_id: params[:balance_id],
        to_location_id: params[:to_location_id],
        quantity: params[:quantity].to_i,
        user: params[:user].presence || "warehouse"
      ).call
      flash_now :notice, "Moved #{movement.quantity} of #{movement.item.sku} to #{movement.to_location.code}"
    rescue Inventory::Putaway::Error => e
      flash_now :error, e.message
    rescue ActiveRecord::StaleObjectError
      flash_now :error, "Balance changed. Please retry."
    end
    redirect "/putaway"
  end
end