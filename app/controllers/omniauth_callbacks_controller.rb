# frozen_string_literal: true

class OmniauthCallbacksController < ApplicationController
  include Admitting

  SIGN_IN = "sign_in"

  allow_unauthenticated_access

  def google_oauth2
    auth = request.env["omniauth.auth"]
    return redirect_to(login_path, alert: t("auth.oauth_failed")) if auth.blank?

    if authenticated? && !signing_in?
      return redirect_to(profile_path, alert: t("auth.google_taken")) if google_taken?(auth)

      current_user.link_google!(auth)
      return redirect_to(profile_backup_path, notice: t("auth.drive_connected")) if current_user.drive_linked?

      redirect_to(profile_path, notice: t("auth.google_linked"))
    else
      remember_return_path(path_behind_gate(request.env["omniauth.origin"]))
      existing = User.known_to_google(auth).present?
      admit(User.for_google(auth, locale: interface_locale), created: !existing)
    end
  rescue StandardError => e
    Rails.logger.error("google_oauth2 callback failed: #{e.class}: #{e.message}")
    redirect_to(login_path, alert: t("auth.oauth_failed"))
  end

  def failure
    remember_return_path(path_behind_gate(params[:origin])) unless authenticated?
    return redirect_to(login_path, alert: t("auth.oauth_failed")) unless authenticated?
    return redirect_to(origin_path, allow_other_host: false) unless params[:message] == "access_denied"
    return redirect_to(profile_backup_path, alert: t("auth.drive_declined")) if current_user.google_linked?

    redirect_to(profile_path)
  end

  private

  def interface_locale
    @interface_locale ||= Locales.for_signup(
      page: request.env["omniauth.params"].to_h["locale"],
      stored: cookies[:locale],
      header: browser_locale,
      country: visitor_country
    )
  end

  def signing_in? = request.env["omniauth.params"].to_h["intent"] == SIGN_IN

  def origin_path
    origin = params[:origin].to_s
    own_path?(origin) ? origin : desk_path
  end

  def google_taken?(auth)
    others = User.where.not(id: current_user.id)
    address = auth.info.email.to_s.downcase.presence
    others.exists?(google_uid: auth.uid) || (address.present? && others.exists?(email: address))
  end
end
