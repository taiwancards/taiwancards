# frozen_string_literal: true

class SitemapsController < ApplicationController
  allow_unauthenticated_access
  skip_before_action :redirect_to_localized_url, raise: false

  GZIP = "application/gzip"

  def index
    render_xml(cached("index") { sitemap.index_xml })
  end

  def show
    name = params[:name].to_s
    return head(:not_found) unless cached("names") { sitemap.names }.include?(name)

    body = cached(name) {
      sitemap.urlset_xml(name)&.then { ActiveSupport::Gzip.compress(it, Zlib::BEST_COMPRESSION) }
    }
    return head(:not_found) if body.blank?

    cache_at_the_edge
    send_data(body, type: GZIP, disposition: :inline)
  end

  private

  def sitemap = @sitemap ||= Site::Sitemap.new(origin: request.base_url)

  def cached(part, &) = Rails.cache.fetch(["sitemaps", request.base_url, part], expires_in: ContentCache::TTL, &)

  def render_xml(body)
    cache_at_the_edge
    render(xml: body)
  end
end
