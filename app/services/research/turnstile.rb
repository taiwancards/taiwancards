# frozen_string_literal: true

require "net/http"

module Research
  class Turnstile
    ORIGIN = "https://challenges.cloudflare.com"
    SCRIPT = "#{ORIGIN}/turnstile/v0/api.js?render=explicit".freeze
    VERIFY_URL = "#{ORIGIN}/turnstile/v0/siteverify".freeze
    TEST_SITE_KEY = "1x00000000000000000000AA"
    TEST_SECRET_KEY = "1x0000000000000000000000000000000AA"
    TEST_HOSTNAME = "example.com"
    TOKEN_LIMIT = 2048
    TIMEOUT = 5

    def self.site_key = ENV["TURNSTILE_SITE_KEY"].presence || fallback(TEST_SITE_KEY)

    def self.secret_key = ENV["TURNSTILE_SECRET_KEY"].presence || fallback(TEST_SECRET_KEY)

    def self.configured? = site_key.present? && secret_key.present?

    def self.fallback(key) = Rails.env.production? ? nil : key

    def initialize(secret: self.class.secret_key)
      @secret = secret
    end

    def verify(token, host:)
      return false if @secret.blank? || !token.is_a?(String) || token.empty? || token.length > TOKEN_LIMIT

      answer = JSON.parse(deliver(token).body.to_s)
      answer["success"] == true && answer["hostname"] == expected_hostname(host)
    rescue StandardError => e
      Rails.logger.warn("Turnstile verification failed: #{e.class}")
      false
    end

    private

    def expected_hostname(host) = @secret == TEST_SECRET_KEY ? TEST_HOSTNAME : host

    def deliver(token)
      uri = URI(VERIFY_URL)
      req = Net::HTTP::Post.new(uri)
      req.set_form_data("secret" => @secret, "response" => token)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.open_timeout = TIMEOUT
      http.read_timeout = TIMEOUT
      http.write_timeout = TIMEOUT
      http.max_retries = 0
      http.request(req)
    end
  end
end
