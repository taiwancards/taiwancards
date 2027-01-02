# frozen_string_literal: true

class SettingsController < ApplicationController
  def edit
    @preferences = Study::Preferences.for(current_user)
    @settings = @preferences.settings
  end

  def update
    overrides = Study::Preferences.sanitize(with_pace(settings_params))
    facets = Study::Preferences.sanitize_facets(settings_params)
    current_user.write_prefs(Study::Preferences::PREFS_KEY => stored_overrides.merge(overrides, facets))
    current_user.save!
    apply_installation_defaults(overrides) if current_user.admin? && params[:as_default].present?
    redirect_to(edit_settings_path, notice: t("settings.updated"))
  end

  def destroy
    current_user.write_prefs(Study::Preferences::PREFS_KEY => {})
    current_user.save!
    redirect_to(edit_settings_path, notice: t("settings.restored"))
  end

  private

  def stored_overrides
    current_user.prefs[Study::Preferences::PREFS_KEY] || {}
  end

  def settings_params
    params.expect(setting: [:pace, *Study::Preferences::KEYS.map(&:to_sym), {extra_facets: []}]).to_h
  end

  def with_pace(submitted)
    retention = Study::Preferences::PACES[submitted["pace"]]
    return submitted if retention.nil? || exact_changed?(submitted)

    submitted.merge("desired_retention" => retention)
  end

  def exact_changed?(submitted)
    exact = submitted["desired_retention"]
    exact.present? && (exact.to_f - Study::Preferences.for(current_user).desired_retention).abs > Float::EPSILON
  end

  def apply_installation_defaults(overrides)
    settings = Setting.instance
    settings.update!(data: settings.data.merge(overrides))
  end
end
