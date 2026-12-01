# frozen_string_literal: true

class FingerprintedAssets
  PATTERN = %r{\A/assets/.+-[0-9a-f]{8}(?:\.[A-Za-z0-9]+)+\z}
  FOREVER = "public, max-age=31536000, immutable"
  SERVED = [200, 206, 304].freeze

  def initialize(app)
    @app = app
  end

  def call(env)
    status, headers, body = @app.call(env)
    headers["cache-control"] = FOREVER if SERVED.include?(status.to_i) && env["PATH_INFO"].to_s.match?(PATTERN)
    [status, headers, body]
  end
end
