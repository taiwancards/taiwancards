# frozen_string_literal: true

class OnboardingController < ApplicationController
  def show
    @back = origin
  end

  def create
    start = Onboarding::Start.new(current_user, goal: params[:goal], level: params[:level], known: params[:known])
    return redirect_to(onboarding_start_path(back: origin), alert: t("onboarding.pick_one")) unless start.valid?

    start.call
    redirect_to(after_start_path(start))
  end

  private

  def after_start_path(start)
    return origin if origin && !home?(origin)
    return placement_path if start.placement?

    desk_path
  end

  def origin
    return @origin if defined?(@origin)

    @origin = [params[:back], referring_path].find { |path|
      path.is_a?(String) && own_path?(path) && !start_page?(path)
    }
  end

  def start_page?(path) = bare(path) == bare(onboarding_start_path)

  def home?(path) = [root_path, desk_path].map { |home| bare(home) }.include?(bare(path))

  def bare(path) = Locales.strip(path.split("?").first)
end
