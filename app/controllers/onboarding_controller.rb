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

  def path
    @path = Onboarding::Path.new(current_user)
  end

  def complete
    key = params[:step].to_s
    return redirect_to(roadmap_path) unless Onboarding::Path::STEPS.key?(key)

    if params[:undo].present?
      current_user.unmark_path_step!(key)
    else
      current_user.mark_path_step!(key)
    end

    redirect_to(roadmap_path)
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
