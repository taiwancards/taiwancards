# frozen_string_literal: true

module Authentication
  extend ActiveSupport::Concern

  DEV_GUEST = :dev_guest
  EDGE_PASS = :edge_pass
  SIGN_IN = :user_id
  COOKIE_LIFETIME = 1.year
  RENEWAL_GAP = 1.day

  included do
    before_action :require_authentication
    after_action :renew_sign_in
    helper_method :authenticated?, :current_user, :true_user, :impersonating?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action(:require_authentication, **options)
    end
  end

  private

  def authenticated?
    current_user.present?
  end

  def true_user
    return @true_user if defined?(@true_user)

    id = signed_in_id
    @true_user = id.present? ? User.find_by(id: id) : nil
    forget_deleted_account if id.present? && @true_user.nil?
    @true_user ||= User.default_owner if request.local? && cookies[DEV_GUEST].blank?
    @true_user
  end

  def forget_deleted_account
    terminate_session
    PubliclyCacheable::PERSONAL.each { |name| cookies.delete(name) }
    cookies.delete(:locale)
  end

  def impersonated_user
    return nil unless true_user&.admin?
    return nil if session[:impersonated_user_id].blank?

    return @impersonated_user if defined?(@impersonated_user)

    @impersonated_user = User.find_by(id: session[:impersonated_user_id])
  end

  def impersonating?
    impersonated_user.present?
  end

  def current_user
    return Current.user if Current.user_resolved?

    Current.user = impersonated_user || true_user
  end

  def require_authentication
    return if authenticated?

    remember_return_path(request.fullpath) if request.get? && request.format.html?
    redirect_to(login_path)
  end

  def start_new_session_for(user)
    Current.user = user
    cookies.delete(DEV_GUEST)
    remember_sign_in(user)
    grant_edge_pass
  end

  def remember_sign_in(user)
    cookies.signed[SIGN_IN] = {
      value: [user.id, Time.current.to_i],
      expires: COOKIE_LIFETIME,
      httponly: true,
      same_site: :lax
    }
  end

  def sign_in_cookie = Array(cookies.signed[SIGN_IN])

  def signed_in_id = sign_in_cookie.first

  def sign_in_due?
    id, stamp = sign_in_cookie
    id.present? && (!stamp.is_a?(Integer) || Time.current.to_i - stamp >= RENEWAL_GAP.to_i)
  end

  def edge_pass = ENV["EDGE_PASS"].presence

  def edge_pass_stale? = edge_pass.present? && cookies[EDGE_PASS] != edge_pass

  def grant_edge_pass
    return if edge_pass.nil?

    cookies[EDGE_PASS] = {value: edge_pass, expires: COOKIE_LIFETIME, httponly: true, same_site: :lax}
  end

  def renew_sign_in
    return if publicly_cacheable?

    if sign_in_due? && true_user&.id == signed_in_id
      remember_sign_in(true_user)
      grant_edge_pass
    elsif edge_pass_stale? && authenticated?
      grant_edge_pass
    end
  end

  def terminate_session
    Current.user = nil
    reset_session
    cookies.delete(SIGN_IN)
    cookies.delete(EDGE_PASS)
    cookies[DEV_GUEST] = "1" if User.signed_in_by_default?
  end
end
