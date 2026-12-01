# frozen_string_literal: true

class ChangelogEdge
  def initialize(base:)
    @base = base.to_s.chomp("/")
  end

  def urls = Locales::ALL.map { |code| "#{@base}#{routes.changelog_path(locale: code)}" }

  def purge = @base.present? && Render::Cloudflare.new.purge(urls)

  private

  def routes = Rails.application.routes.url_helpers
end
