# frozen_string_literal: true

require "net/http"

module Google
  class GrantRevocation
    REVOKE_URL = "https://oauth2.googleapis.com/revoke"
    TIMEOUT = 3

    def self.call(user) = new(user).call

    def initialize(user)
      @user = user
    end

    def call
      token = @user.google_refresh_token.presence || @user.google_access_token.presence
      return false if token.nil?

      response = deliver(token)
      return true if response.code.to_i == 200

      Rails.logger.warn("Google grant revocation for user #{@user.id} answered #{response.code}")
      false
    rescue StandardError => e
      Rails.logger.warn("Google grant revocation for user #{@user.id} failed: #{e.class}")
      false
    end

    private

    def deliver(token)
      uri = URI(REVOKE_URL)
      req = Net::HTTP::Post.new(uri)
      req.set_form_data("token" => token)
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
