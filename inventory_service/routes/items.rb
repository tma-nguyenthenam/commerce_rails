class InventoryApp
  # GET /items — search
  get "/items" do
    @q = params[:q].to_s.strip
    scope = Item.order(:sku)
    scope = scope.where("sku ILIKE ? OR name ILIKE ?", "%#{@q}%", "%#{@q}%") if @q.present?
    @items = scope.limit(100).to_a
    erb :"items/index"
  end

  # GET /items/:sku/edit — edit handling data
  get "/items/:sku/edit" do
    @item = Item.find_by!(sku: params[:sku])
    erb :"items/edit"
  end

  # PUT /items/:sku — update
  put "/items/:sku" do
    verify_csrf!
    item = Item.find_by!(sku: params[:sku])
    item.assign_attributes(
      name: params[:name],
      unit_of_measure: params[:unit_of_measure],
      weight_g: params[:weight_g].presence,
      length_mm: params[:length_mm].presence,
      width_mm: params[:width_mm].presence,
      height_mm: params[:height_mm].presence,
      status: params[:status]
    )
    if item.save
      flash_now :notice, "Item #{item.sku} updated"
      redirect "/items/#{item.sku}/edit"
    else
      @item = item
      @error = item.errors.full_messages.join(", ")
      erb :"items/edit"
    end
  end
end