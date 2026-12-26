# frozen_string_literal: true

class LocalesController < ApplicationController
  allow_unauthenticated_access

  def update
    code = params[:code].to_s
    return redirect_to(back_here(I18n.locale)) unless Locales.known?(code)

    cookies[:locale] = {value: code, expires: Authentication::COOKIE_LIFETIME, same_site: :lax}
    choose_language(code) if authenticated?

    redirect_to(back_here(code))
  end

  private

  def back_here(code)
    Locales.swap(request.referer.presence || root_path(locale: code), code)
  end

  def choose_language(code)
    first = !current_user.language_chosen?
    current_user.choose_language!(code)
    welcome if first
  end

  def welcome
    Reminders::Dispatch.welcome(current_user)
  rescue StandardError => e
    Rails.logger.error("welcome email failed: #{e.class}: #{e.message}")
  end
end
