# frozen_string_literal: true

module AgeConfirmation
  extend ActiveSupport::Concern

  ADULT_COOKIE = "adult"
  COOKIE_LIFETIME = 400.days

  included { helper_method :adult? }

  private

  def adult?
    return impersonating? || current_user.adult? if authenticated?

    cookies[ADULT_COOKIE].present?
  end

  def confirm_adult
    return remember_adult_guest unless authenticated?

    current_user.confirm_adult! unless impersonating?
  end

  def remember_adult_guest
    cookies[ADULT_COOKIE] = {value: "1", expires: COOKIE_LIFETIME, httponly: true, same_site: :lax}
  end
end
