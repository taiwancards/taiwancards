# frozen_string_literal: true

class SignInCodesController < ApplicationController
  include Admitting

  EMAIL = :sign_in_email
  TRAP = :nickname
  BY_EMAIL = "email"

  allow_unauthenticated_access
  skip_forgery_protection only: :create
  before_action :leave_signed_in
  before_action :refuse_cross_site, only: :create
  before_action :require_address, only: %i[show verify]

  rate_limit(to: 5, within: 15.minutes, only: :create, name: "sign-in-code", with: -> { turn_away(:too_fast) })
  rate_limit(to: 15, within: 15.minutes, only: :verify, name: "sign-in-verify", with: -> { turn_away(:too_fast) })

  def show
    @email = session[EMAIL]
  end

  def create
    email = SignInCode.address(params[:email])
    return redirect_to(login_path(by: BY_EMAIL), alert: t("auth.code.invalid_email")) if email.nil?

    remember_return_path(path_behind_gate(request.referer))
    user = User.known_by_email(email)
    return remember_and_show(email) if params[TRAP].present? || user&.admin?

    answer = SignInCode.issue(email, known: user.present?)
    return redirect_to(login_path, alert: t("auth.code.busy")) if answer == :busy
    return remember_and_show(email, notice: t("auth.code.#{answer}")) if answer.is_a?(Symbol)

    deliver(email, answer)
  end

  def verify
    email = session[EMAIL]
    return admit_by_email(email) if SignInCode.redeem(email, params[:otp])

    @email = email
    flash.now[:alert] = t("auth.code.wrong")
    render(:show, status: :unprocessable_content)
  end

  private

  def deliver(email, code)
    SignInCodeMailer.code(email:, code:, locale: I18n.locale.to_s).deliver_now
    remember_and_show(email)
  rescue StandardError => e
    SignInCode.where(email:).order(:created_at).last&.delete
    Rails.error.report(e, handled: true)
    redirect_to(login_path, alert: t("auth.code.busy"))
  end

  def refuse_cross_site
    site = request.headers["Sec-Fetch-Site"]
    head(:forbidden) if site.present? && site != "same-origin"
  end

  def remember_and_show(email, notice: nil)
    session[EMAIL] = email
    redirect_to(login_code_path, notice:)
  end

  def admit_by_email(email)
    created = User.known_by_email(email).nil?
    admit(User.for_email(email, locale: signup_locale), created:)
  end

  def signup_locale
    Locales.for_signup(
      page: params[:locale],
      stored: cookies[:locale],
      header: browser_locale,
      country: visitor_country
    )
  end

  def leave_signed_in
    redirect_to(desk_path) if authenticated?
  end

  def require_address
    redirect_to(login_path) if session[EMAIL].blank?
  end

  def turn_away(reason)
    redirect_to((action_name == "verify" ? login_code_path : login_path), alert: t("auth.code.#{reason}"))
  end
end
