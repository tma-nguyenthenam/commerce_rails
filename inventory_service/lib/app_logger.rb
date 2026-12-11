require 'logger'

module AppLogger
  def self.logger
    @logger ||= begin
      log = Logger.new(STDOUT)
      log.level = Logger::INFO
      log
    end
  end
end
