# frozen_string_literal: true

class FingerprintedAssets
  PATTERN = %r{\A/assets/.+-[0-9a-f]{8}(?:\.[A-Za-z0-9]+)+\z}
  FOREVER = "public, max-age=31536000, immutable"
  NEVER = "no-store"
  SERVED = [200, 206, 304].freeze

  def initialize(app)
    @app = app
  end

  def call(env)
    status, headers, body = @app.call(env)
    if env["PATH_INFO"].to_s.match?(PATTERN)
      headers["cache-control"] = SERVED.include?(status.to_i) ? FOREVER : NEVER
    end

    [status, headers, body]
  end
end
