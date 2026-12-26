# frozen_string_literal: true

threads_count = ENV.fetch("RAILS_MAX_THREADS", 3).to_i
threads(threads_count, threads_count)

port(ENV.fetch("PORT", 3000))

plugin(:tmp_restart)

pidfile(ENV["PIDFILE"]) if ENV["PIDFILE"]

worker_count = ENV.fetch("WEB_CONCURRENCY", 0).to_i

if worker_count > 1
  workers(worker_count)
  preload_app!

  before_fork do
    Rails.logger.info(Content::Preload.new.call.to_s) if defined?(Content::Preload)
    Process.warmup
    ActiveRecord::Base.connection_pool.disconnect! if defined?(ActiveRecord::Base)
  end

  before_worker_boot { ActiveRecord::Base.establish_connection if defined?(ActiveRecord::Base) }
  before_worker_shutdown { ActiveRecord::Base.connection_pool.disconnect! if defined?(ActiveRecord::Base) }
else
  after_booted do
    Content::Preload.new.call if defined?(Content::Preload)
    Process.warmup
  end
end

after_booted { Deploy::EdgeRefresh.later if defined?(Deploy::EdgeRefresh) }
