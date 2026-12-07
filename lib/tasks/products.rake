namespace :products do
  desc "Bước 8 (RELEASE 2): điền products.title từ products.name theo từng lô"
  task backfill_title: :environment do
    batch_size = ENV.fetch("BATCH_SIZE", 1_000).to_i
    pause = ENV.fetch("PAUSE", 0.1).to_f
    total = 0

    # Chỉ xử lý dòng CHƯA có title -> chạy lại bao nhiêu lần cũng được (resumable),
    # bị ngắt giữa chừng thì chạy lại sẽ tiếp tục từ chỗ dở.
    # in_batches: mỗi lần lấy một lô theo khóa chính, không nạp cả bảng vào RAM.
    Product.where(title: nil).in_batches(of: batch_size) do |batch|
      total += batch.update_all("title = name") # SQL thuần: không tạo object Ruby, không chạy callback
      sleep(pause) # nhường DB cho request thật (rate limit)
    end

    puts "Backfill xong: #{total} dòng. Còn thiếu title: #{Product.where(title: nil).count}"
  end

  desc "Initial sync products to inventory items"
  task initial_sync: :environment do
    products_batch = Product.all.find_in_batches(batch_size: 500) do |batch|
      messages = batch.map do |product|
        {
          topic: 'products.initial-sync',
          key: product.id.to_s,
          payload: {
            event_type: 'product_created',
            product_id: product.id,
            data: product_data(product),
            timestamp: Time.now.iso8601
          }.to_json
        }
      end

      Karafka.producer.produce_many_sync(messages)
    end
  end

  def product_id_to_sku(product_id)
    format("SKU%05d", product_id)
  end  

  def product_data(product)
    {
      sku: product_id_to_sku(product.id),
      product_id: product.id,
      name: product.name
    }.as_json
  end
end
