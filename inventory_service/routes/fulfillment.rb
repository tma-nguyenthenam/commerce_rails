class InventoryApp
  # GET /fulfillment — queue
  get "/fulfillment" do
    @scope = params[:scope].presence || "open"
    base = FulfillmentOrder.includes(:warehouse, fulfillment_lines: :item).order(created_at: :asc)
    @orders = case @scope
              when "open"    then base.where.not(status: %w[shipped cancelled])
              when "pending" then base.where(status: "pending")
              when "packed"  then base.where(status: "packed")
              when "shipped" then base.where(status: "shipped")
              else base
              end.limit(100).to_a
    @expired_allocations = Allocation.where(status: "allocated").where("expires_at < ?", Time.current).count
    erb :"fulfillment/index"
  end

  # GET /fulfillment/:id — detail
  get "/fulfillment/:id" do
    @order = FulfillmentOrder.includes(fulfillment_lines: :item).find(params[:id])
    @lines = @order.fulfillment_lines.sort_by { |l| l.item.sku }
    erb :"fulfillment/show"
  end

  # GET /fulfillment/:id/pick — pick list grouped by bin
  get "/fulfillment/:id/pick" do
    @order = FulfillmentOrder.includes(fulfillment_lines: { allocations: :balance }).find(params[:id])
    if @order.status == "pending"
      flash_now :error, "Order is not allocated yet"
      redirect "/fulfillment/#{@order.id}"
    end
    # Group allocations by bin location
    @picks = @order.fulfillment_lines.flat_map(&:allocations)
      .select { |a| a.status == "allocated" }
      .group_by { |a| a.balance.location }
    @picks = @picks.sort_by { |loc, _| [loc.code] }.to_h
    erb :"fulfillment/pick"
  end

  # POST /fulfillment/:id/pick — pick an allocation
  post "/fulfillment/:id/pick" do
    verify_csrf!
    order = FulfillmentOrder.find(params[:id])
    allocation = Allocation.find(params[:allocation_id])
    begin
      Inventory::Pick.new(
        allocation: allocation,
        scanned_bin_code: params[:bin_code],
        quantity: params[:quantity].to_i,
        user: params[:user].presence || "picker"
      ).call
      flash_now :notice, "Picked #{params[:quantity]} of #{allocation.fulfillment_line.item.sku}"
    rescue Inventory::Pick::Error => e
      flash_now :error, e.message
    rescue ActiveRecord::StaleObjectError
      flash_now :error, "Balance changed. Please retry."
    end
    redirect "/fulfillment/#{order.id}/pick"
  end

  # GET /fulfillment/:id/pack — packing form
  get "/fulfillment/:id/pack" do
    @order = FulfillmentOrder.includes(fulfillment_lines: :item, fulfillment_packages: :fulfillment_package_items).find(params[:id])
    unless %w[picking packed].include?(@order.status)
      flash_now :error, "Order is not ready for packing"
      redirect "/fulfillment/#{@order.id}"
    end
    @lines = @order.fulfillment_lines.sort_by { |l| l.item.sku }
    @packages = @order.fulfillment_packages.order(:package_number).to_a
    erb :"fulfillment/pack"
  end

  # POST /fulfillment/:id/pack — add a package
  post "/fulfillment/:id/packages" do
    verify_csrf!
    order = FulfillmentOrder.find(params[:id])
    begin
      pkg = Inventory::Pack.new(
        order: order,
        package_number: order.fulfillment_packages.maximum(:package_number).to_i + 1,
        length_mm: params[:length_mm].presence,
        width_mm: params[:width_mm].presence,
        height_mm: params[:height_mm].presence,
        weight_g: params[:weight_g].presence,
        items: parse_package_items(params[:items]),
        user: params[:user].presence || "packer"
      ).call
      flash_now :notice, "Package ##{pkg.package_number} added"
    rescue Inventory::Pack::Error => e
      flash_now :error, e.message
    end
    redirect "/fulfillment/#{order.id}/pack"
  end

  # POST /fulfillment/:id/complete_packing — finalize
  post "/fulfillment/:id/complete_packing" do
    verify_csrf!
    order = FulfillmentOrder.find(params[:id])
    begin
      Inventory::Pack.new(order: order, finalize: true).call
      flash_now :notice, "Order packed. Ready to ship."
      redirect "/fulfillment/#{order.id}"
    rescue Inventory::Pack::Error => e
      flash_now :error, e.message
      redirect "/fulfillment/#{order.id}/pack"
    end
  end

  # POST /fulfillment/:id/cancel — cancel before pickup
  post "/fulfillment/:id/cancel" do
    verify_csrf!
    order = FulfillmentOrder.find(params[:id])
    begin
      Inventory::Release.new(order: order, user: params[:user].presence || "supervisor").call
      flash_now :notice, "Order cancelled and stock released"
    rescue StandardError => e
      flash_now :error, e.message
    end
    redirect "/fulfillment/#{order.id}"
  end

  get "/fulfillment/:id/update_allocate" do
    # verify_csrf!
    fulfillment_order = FulfillmentOrder.find(params[:id])
    begin
      Inventory::Allocate.new(
        fulfillment_order: fulfillment_order
      ).call
      flash_now :notice, "Order has been allocated"
    rescue StandardError => e
      flash_now :error, e.message
    end
    redirect "/fulfillment/#{fulfillment_order.id}"
  end

  get "/fulfillment/:id/ready_to_ship" do
    fulfillment_order = FulfillmentOrder.find(params[:id])
    begin
      fulfillment_order.mark_ready_to_ship!(shipment_ref: SecureRandom.uuid)
      flash_now :notice, "Ready to ship, shipment ref created"
    rescue StandardError => e
      flash_now :error, e.message
    end
    redirect "/fulfillment/#{fulfillment_order.id}"
  end

  private

  def parse_package_items(raw)
    return [] if raw.blank?
    raw.values.select { |i| i[:item_id].present? && i[:quantity].to_i.positive? }
       .map { |i| { item_id: i[:item_id], quantity: i[:quantity].to_i } }
  end
end