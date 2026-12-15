# frozen_string_literal: true

class SessionsController < ApplicationController
  allow_unauthenticated_access only: %i[new examples]
  publicly_cacheable only: :examples

  def new
    remember_return_path(params[:return_to].to_s) if params[:return_to].present?
    remember_return_path(path_behind_gate(request.referer))
    remember_return_path(referring_path) if session[:return_to].blank? && !flash[:signed_out]
  end

  def examples
    return unless authenticated?

    asked = params[:return_to].to_s
    redirect_to(own_path?(asked) ? asked : sentences_path)
  end

  def destroy
    terminate_session
    session.delete(:return_to)
    redirect_to(login_path, notice: t("auth.signed_out"), flash: {signed_out: true})
  end

  private

  def address_to_translate = action_name == "examples" ? request.path : super
end
