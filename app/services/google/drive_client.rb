# frozen_string_literal: true

require "net/http"

module Google
  class DriveClient
    class Error < StandardError
    end

    TOKEN_URL = "https://oauth2.googleapis.com/token"
    UPLOAD_URL = "https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart&fields=id,name"
    FILES_URL = "https://www.googleapis.com/drive/v3/files"
    NAME_PREFIX = "taiwancards-progress-"
    OPEN_TIMEOUT = 5
    READ_TIMEOUT = 20
    UNREACHABLE = [Timeout::Error, SocketError, SystemCallError, OpenSSL::SSL::SSLError, IOError].freeze

    def initialize(user)
      @user = user
    end

    def upload(name:, content:, mime: "application/gzip")
      boundary = "taiwancards-#{SecureRandom.hex(8)}"
      body = "--#{boundary}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n"
      body << {name:}.to_json
      body << "\r\n--#{boundary}\r\nContent-Type: #{mime}\r\n\r\n"
      body << content
      body << "\r\n--#{boundary}--"
      parse(request(:post, UPLOAD_URL, body:, content_type: "multipart/related; boundary=#{boundary}"))
    end

    def backups
      uri = URI(FILES_URL)
      uri.query = URI.encode_www_form(
        q: "name contains '#{NAME_PREFIX}' and trashed = false",
        orderBy: "createdTime desc",
        fields: "files(id,name,createdTime)",
        pageSize: 50
      )
      parse(request(:get, uri.to_s)).fetch("files", [])
    end

    def download(file_id)
      request(:get, "#{FILES_URL}/#{file_id}?alt=media")
    end

    def sync_scopes!
      refresh!
      @user.google_scopes
    end

    private

    def access_token
      @access_token ||= begin
        refresh!
        @user.google_access_token
      end
    end

    def refresh!
      raise Error, "Google account is not connected" if @user.google_refresh_token.blank?

      uri = URI(TOKEN_URL)
      req = Net::HTTP::Post.new(uri)
      req.set_form_data(
        "grant_type" => "refresh_token",
        "refresh_token" => @user.google_refresh_token,
        "client_id" => ENV.fetch("GOOGLE_OAUTH_CLIENT_ID", nil),
        "client_secret" => ENV.fetch("GOOGLE_OAUTH_CLIENT_SECRET", nil)
      )
      data = parse(deliver(uri, req).body)
      raise Error, data["error_description"] || "Token refresh failed" if data["access_token"].blank?

      @user.update!(
        google_access_token: data["access_token"],
        google_token_expires_at: Time.current + data["expires_in"].to_i.seconds,
        google_scopes: @user.widened_google_scopes(data["scope"])
      )
    end

    def request(method, url, body: nil, content_type: nil)
      uri = URI(url)
      klass = method == :post ? Net::HTTP::Post : Net::HTTP::Get
      req = klass.new(uri)
      req["Authorization"] = "Bearer #{access_token}"
      req["Content-Type"] = content_type if content_type
      req.body = body if body

      response = deliver(uri, req)
      unless response.code.to_i.between?(200, 299)
        reason = refusal(response)
        Rails.logger.error("Google Drive API #{response.code} for user #{@user.id}: #{response.body}")
        raise Error, "Google Drive API #{response.code}: #{reason}"
      end

      response.body
    end

    def deliver(uri, req)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.open_timeout = OPEN_TIMEOUT
      http.read_timeout = READ_TIMEOUT
      http.write_timeout = READ_TIMEOUT
      http.max_retries = 0
      http.request(req)
    rescue *UNREACHABLE => e
      Rails.logger.error("Google request to #{uri.host} failed for user #{@user.id}: #{e.class}: #{e.message}")
      raise Error, "Google could not be reached, please try again"
    end

    def parse(body)
      data = JSON.parse(body.to_s)
      raise Error, "Google sent an unexpected answer" unless data.is_a?(Hash)

      data
    rescue JSON::ParserError
      raise Error, "Google sent an unexpected answer"
    end

    def refusal(response)
      JSON.parse(response.body).dig("error", "message").to_s.truncate(300).presence ||
        response.body.to_s.truncate(300)
    rescue JSON::ParserError
      response.body.to_s.truncate(300)
    end
  end
end
