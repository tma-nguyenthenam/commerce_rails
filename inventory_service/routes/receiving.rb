class InventoryApp
  # GET /receiving — list inbound shipments
  get "/receiving" do
    @scope = params[:scope].presence || "awaiting"
    base = InboundShipment.includes(:warehouse, :inbound_lines).order(created_at: :desc)
    @shipments = case @scope
                 when "awaiting" then base.where(status: %w[expected receiving])
                 when "closed"   then base.where(status: "closed")
                 else base
                 end.limit(100).to_a
    erb :"receiving/index"
  end

  # GET /receiving/new — form to create inbound shipment
  get "/receiving/new" do
    @shipment = InboundShipment.new(warehouse_id: @warehouse&.id)
    @items = Item.active.order(:sku).to_a
    erb :"receiving/new"
  end

  # POST /receiving — create
  post "/receiving" do
    verify_csrf!
    shipment = InboundShipment.new(
      reference: params[:reference].to_s.strip,
      supplier_name: params[:supplier_name].to_s.strip,
      warehouse_id: params[:warehouse_id],
      expected_at: params[:expected_at].presence,
      notes: params[:notes]
    )
    lines = (params[:lines] || {}).values.select { |l| l[:item_id].present? && l[:expected_quantity].to_i.positive? }
    lines.each do |l|
      shipment.inbound_lines.build(item_id: l[:item_id], expected_quantity: l[:expected_quantity].to_i)
    end

    if shipment.save
      flash_now :notice, "Inbound shipment #{shipment.reference} created"
      redirect "/receiving/#{shipment.reference}"
    else
      @shipment = shipment
      @items = Item.active.order(:sku).to_a
      @error = shipment.errors.full_messages.join(", ")
      erb :"receiving/new"
    end
  end

  # GET /receiving/:ref — receiving page
  get "/receiving/:ref" do
    @shipment = InboundShipment.includes(inbound_lines: :item).find_by!(reference: params[:ref])
    @lines = @shipment.inbound_lines.sort_by { |l| l.item.sku }
    erb :"receiving/show"
  end

  # POST /receiving/:ref/receive — receive a line
  post "/receiving/:ref/receive" do
    verify_csrf!
    shipment = InboundShipment.find_by!(reference: params[:ref])
    line = shipment.inbound_lines.find(params[:line_id])
    good = params[:good_quantity].to_i
    damaged = params[:damaged_quantity].to_i

    if good.zero? && damaged.zero?
      flash_now :error, "Enter a quantity"
      redirect "/receiving/#{shipment.reference}"
    end

    begin
      Inventory::ReceiveStock.new(
        line: line,
        good_quantity: good,
        damaged_quantity: damaged,
        user: params[:user].presence || session[:username]
      ).call
      flash_now :notice, "Received #{good} good / #{damaged} damaged of #{line.item.sku}"
    rescue Inventory::ReceiveStock::Error => e
      flash_now :error, e.message
    rescue ActiveRecord::StaleObjectError
      flash_now :error, "Balance was changed by someone else. Please retry."
    end
    redirect "/receiving/#{shipment.reference}"
  end

  # POST /receiving/:ref/close — close a shipment
  post "/receiving/:ref/close" do
    verify_csrf!
    shipment = InboundShipment.find_by!(reference: params[:ref])
    short = shipment.inbound_lines.any? { |l| l.remaining.positive? }
    if short && params[:short_received_note].blank?
      flash_now :error, "Shipment is short-received. Provide a note to close."
    else
      shipment.update!(status: "closed", notes: [shipment.notes, params[:short_received_note]].compact.join("\n"))
      flash_now :notice, "Shipment #{shipment.reference} closed"
    end
    redirect "/receiving/#{shipment.reference}"
  end

  # POST /receiving/:ref/receive-to — mark received (all lines complete)
  post "/receiving/:ref/mark_received" do
    verify_csrf!
    shipment = InboundShipment.find_by!(reference: params[:ref])
    if shipment.inbound_lines.all? { |l| l.remaining.zero? }
      shipment.update!(status: "received", received_at: Time.current)
      flash_now :notice, "Shipment marked received"
    else
      flash_now :error, "Not all lines are complete"
    end
    redirect "/receiving/#{shipment.reference}"
  end
end