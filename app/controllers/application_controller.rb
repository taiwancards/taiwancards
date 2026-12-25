# frozen_string_literal: true

class ApplicationController < ActionController::Base
  include Returning
  include Authentication
  include Authorization
  include Voiced
  include ReadOnlyImpersonation
  include PubliclyCacheable
  include MandarinLang
  include FormTokens

  allow_browser versions: :modern, unless: :any_browser?

  stale_when_importmap_changes

  prepend_around_action :switch_locale
  around_action :switch_time_zone
  before_action :redirect_to_localized_url
  before_action :follow_account_language
  after_action :track_activity

  rescue_from ActiveRecord::RecordNotFound, with: :render_not_found

  helper_method :lexeme_page_path, :address_to_translate

  def lexeme_page_path(lexeme)
    case lexeme.kind.to_s
    when "character"
      character_path(lexeme.text)
    when "radical"
      radical_path(lexeme.text)
    when "sentence"
      sentence_path(lexeme)
    when "measure_word"
      liangci_entry_path(lexeme.text)
    when "particle"
      zhuci_entry_path(lexeme.text)
    else
      dict_entry_path(lexeme.text)
    end
  end

  private

  def any_browser? = false

  def address_to_translate = request.fullpath

  def numeric_id(value)
    value.to_s.match?(/\A\d+\z/) ? value : nil
  end

  def render_not_found
    switch_locale do
      respond_to do |format|
        format.html { render("shared/not_found", status: :not_found, layout: true) }
        format.any { head(:not_found) }
      end
    end
  end

  def track_activity
    return if impersonating?
    return unless response.successful? || response.redirect?
    return unless counted_format?

    current_user&.seen!(country: request.headers["CF-IPCountry"])
    ActivityEvent.record(
      user: current_user,
      controller: controller_path,
      action: action_name,
      verb: request.request_method,
      path: Locales.strip(request.path),
      details: activity_details
    )
  end

  def counted_format? = request.format.html?

  def activity_details = nil

  def switch_locale(&action)
    I18n.with_locale(
      Locales.resolve(url: params[:locale], stored: stored_locale, header: browser_locale, country: visitor_country),
      &action
    )
  end

  def switch_time_zone(&action)
    Time.use_zone(current_user&.zone || Time.zone_default, &action)
  end

  def redirect_to(target, **)
    super(localized_target(target), **)
  end

  def localized_target(target)
    return target unless target.is_a?(String)

    path = target.delete_prefix(request.base_url)
    return target unless Locales.prefixable?(path)

    Locales.swap(target, I18n.locale)
  end

  def stored_locale = current_user&.locale.presence || cookies[:locale].presence

  def browser_locale = request.headers["Accept-Language"]

  def visitor_country = request.headers["CF-IPCountry"]

  def default_url_options = {locale: I18n.locale}

  def redirect_to_localized_url
    return if params[:locale].present?
    return unless Locales.addressable?(request) && localized_route?

    target = Locales.swap(request.fullpath, I18n.locale)
    return unless target.start_with?("/#{I18n.locale}")

    redirect_to(target, status: :moved_permanently)
  end

  def localized_route? = request.route_uri_pattern.to_s.start_with?("(/:locale)", "/(:locale)")

  def follow_account_language
    return if impersonating? || !Locales.addressable?(request)

    shown = Locales.prefix(request.path)
    language = current_user&.locale
    return if shown.nil? || shown == language || !Locales.known?(language)

    flash.keep
    redirect_to(Locales.swap(request.fullpath, language))
  end
end
