# frozen_string_literal: true

module Deploy
  module DerivedCaches
    module_function

    def refresh
      ContentCache.clear
      Site::Counts.warm!
      Site::Sitemap.warm!
      Pronunciation::SyllableIndex.for
      Pronunciation::Catalog.entries
    end

    def edge_configured? = Render::Cloudflare.configured?

    def purge_edge
      host = app_host
      host ? Render::Cloudflare.new.purge_hosts([host]) : Render::Cloudflare.new.purge_everything
    end

    def app_host
      url = ENV["APP_URL"].to_s.strip
      url.empty? ? nil : URI.parse(url).host.presence
    rescue URI::InvalidURIError
      nil
    end
  end
end
