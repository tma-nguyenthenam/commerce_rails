class ApplicationConsumer < Karafka::BaseConsumer
  private

  def logger
    Karafka.logger
  end
end
