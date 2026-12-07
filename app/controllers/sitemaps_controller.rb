# frozen_string_literal: true

class SitemapsController < ApplicationController
  allow_unauthenticated_access
  skip_before_action :redirect_to_localized_url, raise: false

  GZIP = "application/gzip"

  def index
    render_xml(sitemap.index_xml)
  end

  def show
    name = params[:name].to_s
    return head(:not_found) unless sitemap.names.include?(name)

    xml = sitemap.urlset_xml(name)
    return head(:not_found) if xml.blank?

    cache_at_the_edge
    send_data(ActiveSupport::Gzip.compress(xml, Zlib::BEST_COMPRESSION), type: GZIP, disposition: :inline)
  end

  private

  def sitemap = @sitemap ||= Site::Sitemap.new(origin: request.base_url)

  def render_xml(body)
    cache_at_the_edge
    render(xml: body)
  end
end
