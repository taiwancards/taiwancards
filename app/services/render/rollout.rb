# frozen_string_literal: true

module Render
  class Rollout
    LIVE = "live"
    UNDERWAY = %w[created queued build_in_progress pre_deploy_in_progress update_in_progress].freeze
    PAUSE = 10
    LIMIT = 60.minutes
    TRIES = 5
    HICCUPS = [Api::Failed, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError].freeze

    class Stopped < StandardError
    end

    def initialize(api: Api.new, io: $stdout, pause: PAUSE)
      @api = api
      @io = io
      @pause = pause
    end

    def call
      deploy = @api.deploy!
      id = deploy.fetch("id")
      status = announce(id, deploy.fetch("status"))
      deadline = LIMIT.from_now

      while UNDERWAY.include?(status)
        raise Stopped, "#{id} is still #{status} after #{LIMIT.inspect}; look at the Render dashboard" if deadline.past?

        sleep(@pause)
        current = status_of(id)
        announce(id, current) if current != status
        status = current
      end

      raise Stopped, "#{id} ended as #{status}; the previous version stays live" if status != LIVE

      status
    end

    private

    def announce(id, status)
      @io.puts("release: #{id} #{status.tr("_", " ")}")
      status
    end

    def status_of(id)
      tries = 0
      begin
        @api.deploy(id).fetch("status")
      rescue *HICCUPS
        raise if (tries += 1) >= TRIES

        sleep(@pause)
        retry
      end
    end
  end
end
