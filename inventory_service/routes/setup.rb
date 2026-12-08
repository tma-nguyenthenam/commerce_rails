class InventoryApp
  # GET /setup/locations — list warehouses and their location tree
  get "/setup/locations" do
    @warehouses = Warehouse.order(:code).all
    @locations_by_warehouse = @warehouses.each_with_object({}) do |wh, memo|
      memo[wh.id] = wh.locations.order(:code).to_a
    end
    erb :"setup/locations"
  end

  # POST /setup/locations — create a location
  post "/setup/locations" do
    verify_csrf!
    wh = Warehouse.find(params[:warehouse_id])
    loc = wh.locations.new(
      code: params[:code].to_s.strip.upcase,
      location_type: params[:location_type],
      parent_id: params[:parent_id].presence,
      status: params[:status].presence || "active"
    )
    if loc.save
      flash_now :notice, "Location #{loc.code} created"
    else
      flash_now :error, loc.errors.full_messages.join(", ")
    end
    redirect "/setup/locations"
  end

  # POST /setup/warehouses — create a warehouse (one-time)
  post "/setup/warehouses" do
    verify_csrf!
    wh = Warehouse.new(
      code: params[:code].to_s.strip.upcase,
      name: params[:name],
      timezone: params[:timezone].presence || "Asia/Ho_Chi_Minh",
      active: true
    )
    if wh.save
      flash_now :notice, "Warehouse #{wh.code} created"
    else
      flash_now :error, wh.errors.full_messages.join(", ")
    end
    redirect "/setup/locations"
  end

  get "/api/warehouses" do
    content_type :json
    @warehouses = Warehouse.order(:code).all
    {
      warehouses: @warehouses
    }.to_json
  end
end