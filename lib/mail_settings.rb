# frozen_string_literal: true

module MailSettings
  DEFAULT_PORT = 587
  DEFAULT_DAILY_LIMIT = 100
  DEFAULT_REMINDER_RESERVE = 20
  DEFAULT_SIGN_IN_LIMIT = 30
  LOCAL_FROM_ADDRESS = "newsletter@example.com"

  module_function

  def smtp? = ENV["SMTP_ADDRESS"].present?

  def smtp
    port = integer("SMTP_PORT", DEFAULT_PORT)
    {
      address: ENV.fetch("SMTP_ADDRESS", nil),
      port:,
      user_name: ENV.fetch("SMTP_USERNAME", nil),
      password: ENV.fetch("SMTP_PASSWORD", nil),
      authentication: :plain,
      tls: port == 465,
      enable_starttls_auto: port != 465,
      open_timeout: 10,
      read_timeout: 20
    }
  end

  def url_options(url)
    return {} if url.blank?

    uri = URI(url)
    {host: uri.host, port: (uri.port unless uri.port == uri.default_port), protocol: uri.scheme}.compact
  end

  def local_url = "http://localhost:#{integer("APP_PORT", 3000)}"

  def from_address = ENV["MAIL_FROM_ADDRESS"].presence || (LOCAL_FROM_ADDRESS if Rails.env.local?)

  def reply_to = ENV["MAIL_REPLY_TO"].presence || ENV["SUPPORT_EMAIL"].presence || from_address

  def daily_limit = integer("NEWSLETTER_DAILY_LIMIT", DEFAULT_DAILY_LIMIT)

  def reminder_reserve = integer("NEWSLETTER_REMINDER_RESERVE", DEFAULT_REMINDER_RESERVE)

  def sign_in_daily_limit = integer("SIGN_IN_DAILY_LIMIT", DEFAULT_SIGN_IN_LIMIT)

  def ready?
    Rails.env.local? || [ENV.fetch("SMTP_ADDRESS", nil), ENV.fetch("MAIL_FROM_ADDRESS", nil),
                         ENV.fetch("APP_URL", nil)].all?(&:present?)
  end

  def integer(name, default) = Integer(ENV[name].presence || default)
end
