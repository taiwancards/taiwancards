# frozen_string_literal: true

require "puma"
require "puma/server"

module Print
  class LocalServer
    HOST = "127.0.0.1"
    THREADS = 8

    def self.open
      server = new
      yield(server)
    ensure
      server&.close
    end

    attr_reader :url

    def initialize(app: Rails.application)
      @server = Puma::Server.new(app, nil, {min_threads: 1, max_threads: THREADS, log_writer: Puma::LogWriter.null})
      @url = "http://#{HOST}:#{@server.add_tcp_listener(HOST, 0).addr[1]}"
      @server.run
    end

    def close = @server.stop(true)
  end
end
