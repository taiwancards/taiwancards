# frozen_string_literal: true

require "active_support/core_ext/integer/time"

COMPRESSIBLE = %r{\Atext/|\Aapplication/(json|javascript|xml|manifest\+json)}
MIN_COMPRESSED_BYTES = 1024

Rails.application.configure do
  config.enable_reloading = false

  config.eager_load = true

  config.consider_all_requests_local = false

  config.action_controller.perform_caching = true

  config.public_file_server.headers = {"cache-control" => "public, max-age=#{1.hour.to_i}, s-maxage=#{1.year.to_i}"}
  config.middleware.insert_before(ActionDispatch::Static, FingerprintedAssets)

  compressible = -> (_env, _status, headers, _body) {
    next false unless headers["content-type"].to_s.match?(COMPRESSIBLE)

    length = headers["content-length"]
    length.nil? || length.to_i >= MIN_COMPRESSED_BYTES
  }

  config.middleware.use(Rack::Deflater, if: compressible)
  config.middleware.use(Rack::Brotli, if: compressible, sync: false)

  config.log_tags = [:request_id]
  config.logger = ActiveSupport::TaggedLogging.logger($stdout)

  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")

  config.silence_healthcheck_path = "/up"

  config.active_support.report_deprecations = false

  config.cache_store = :solid_cache_store, {namespace: AppRelease.id}

  config.i18n.fallbacks = true

  config.active_record.dump_schema_after_migration = false

  config.active_record.attributes_for_inspect = [:id]

  config.assume_ssl = true
  config.force_ssl = true

  config.hosts += ENV.fetch("APP_HOSTS", "").split(",").map(&:strip).reject(&:empty?)
  config.hosts << ENV["RENDER_EXTERNAL_HOSTNAME"] if ENV["RENDER_EXTERNAL_HOSTNAME"].present?
  config.host_authorization = {exclude: -> (request) { request.path == "/up" }}

  config.solid_errors.send_emails = MailSettings.smtp?
  config.solid_errors.email_from = MailSettings.from_address
  config.solid_errors.email_to = ENV["ADMIN_EMAIL"].presence
  config.solid_errors.email_subject_prefix = "[TaiwanCards]"
  config.solid_errors.email_every_occurrence = false
  config.solid_errors.destroy_after = 30.days

  config.action_mailer.delivery_method = :smtp
  config.action_mailer.smtp_settings = MailSettings.smtp
  config.action_mailer.raise_delivery_errors = true
  config.action_mailer.default_url_options = MailSettings.url_options(ENV.fetch("APP_URL", nil))
end
