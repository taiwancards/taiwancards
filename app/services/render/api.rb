# frozen_string_literal: true

require "net/http"

module Render
  class Api
    class Misconfigured < StandardError
    end

    class Failed < StandardError
    end

    HOST = "https://api.render.com"
    VERSION = "v1"
    TIMEOUT = 30

    def initialize(key: ENV.fetch("RENDER_API_KEY", nil), service: ENV.fetch("RENDER_SERVER", nil))
      @key = key.presence
      @service = service.presence
    end

    def deploy!(clear_cache: false)
      require_settings!
      post("services/#{@service}/deploys", clearCache: clear_cache ? "clear" : "do_not_clear")
    end

    def deploy(id)
      require_settings!
      get("services/#{@service}/deploys/#{id}")
    end

    private

    def require_settings!
      missing = {"RENDER_API_KEY" => @key, "RENDER_SERVER" => @service}.select { |_, value| value.blank? }.keys
      raise Misconfigured, "#{missing.join(" and ")} missing from .env — see .env.dev" if missing.any?
    end

    def get(path) = perform(Net::HTTP::Get, path)

    def post(path, payload)
      perform(Net::HTTP::Post, path) do |request|
        request["Content-Type"] = "application/json"
        request.body = payload.to_json
      end
    end

    def perform(verb, path)
      uri = URI.join(HOST, "/#{VERSION}/#{path}")
      request = verb.new(uri)
      request["Authorization"] = "Bearer #{@key}"
      yield(request) if block_given?

      parse(send_request(uri, request))
    end

    def send_request(uri, request)
      Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
        http.request(request)
      end
    end

    def parse(response)
      unless response.is_a?(Net::HTTPSuccess)
        raise Failed, "Render answered #{response.code}: #{response.body.to_s.truncate(200)}"
      end

      JSON.parse(response.body)
    end
  end
end
