# frozen_string_literal: true

class PageViewsController < ApplicationController
  allow_unauthenticated_access
  skip_forgery_protection
  skip_after_action :track_activity

  def create
    request.session_options[:skip] = true
    payload = JSON.parse(request.raw_post.presence || "{}")
    path = payload["path"].to_s.split("?").first.to_s if payload.is_a?(Hash)
    return head(:no_content) unless path && PageView.route?(path)

    PageView.count!(
      path: "#{payload["site"] == true ? PageView::SITE : ""}#{Locales.strip(path)}",
      locale: Locales.prefix(path).to_s,
      referrer: payload["referrer"],
      host: request.host,
      user_agent: request.user_agent,
      country: request.headers["CF-IPCountry"],
      signed_in: cookies.signed[:user_id].present?,
      via: PageView.entry_from(payload["referrer"], request.host)
    )
    head(:no_content)
  rescue JSON::ParserError
    head(:no_content)
  end

  private

  def any_browser? = true
end
