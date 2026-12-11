
class OutboxPublisher
  TOPIC = "products.changed"

  def publish_pending(limit: 100)
    events = OutboxEvent.uncached do
      OutboxEvent.pending.order(:id).limit(limit).to_a
    end

    puts "[outbox] Found #{events.size} pending event(s)"

    if events.empty?
      puts "[outbox] No pending events"
      return
    end

    events.each do |event|
      publish(event)
    end
  end

  private

  def publish(event)
    event.with_lock do
      if event.published_at.present?
        puts "[outbox] Event already published: #{event.event_id}"
        next
      end

      puts "[outbox] Publishing event..."
      puts "[outbox] Event ID: #{event.event_id}"
      puts "[outbox] Event type: #{event.event_type}"
      puts "[outbox] Aggregate: #{event.aggregate_type}##{event.aggregate_id}"
      puts "[outbox] Kafka topic: #{TOPIC}"

      Karafka.producer.produce_sync(
        topic: TOPIC,
        payload: {
          event_id: event.event_id,
          event_type: event.event_type,
          aggregate_type: event.aggregate_type,
          aggregate_id: event.aggregate_id,
          occurred_at: event.created_at.iso8601,
          data: event.payload
        }.to_json
      )

      event.update!(
        published_at: Time.current,
        attempts: event.attempts + 1,
        last_error: nil
      )

      puts "[outbox] SUCCESS: Event published"
      puts "[outbox] Event ID: #{event.event_id}"
      puts "[outbox] Attempts: #{event.attempts}"
      puts "[outbox] Published at: #{event.published_at}"
    end
  rescue StandardError => e
    event.reload

    event.update!(
      attempts: event.attempts + 1,
      last_error: e.message
    )

    warn "[outbox] FAILED: Event publishing failed"
    warn "[outbox] Event ID: #{event.event_id}"
    warn "[outbox] Error: #{e.class} - #{e.message}"
    warn "[outbox] Attempts: #{event.attempts}"
    warn e.backtrace.first(5).join("\n") if e.backtrace
  end
end
