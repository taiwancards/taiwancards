Rails.application.configure do
  config.dotenv.autorestore = false

  config.i18n.default_locale = :en

  config.enable_reloading = false

  config.eager_load = ENV["CI"].present?

  config.public_file_server.headers = {"cache-control" => "public, max-age=3600"}

  config.consider_all_requests_local = true
  config.cache_store = :null_store

  config.action_dispatch.show_exceptions = :rescuable

  config.action_controller.allow_forgery_protection = false

  config.active_support.deprecation = :stderr
  config.active_support.executor_around_test_case = false

  config.action_controller.raise_on_missing_callback_actions = true

  config.action_mailer.delivery_method = :test
  config.action_mailer.default_url_options = {host: "www.example.com", protocol: "http"}
end
