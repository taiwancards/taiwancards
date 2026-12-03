# frozen_string_literal: true

module SetupHelper
  SETUP_STRIP_QUIET = %w[desks#show onboarding#show study_sessions starter_lessons].to_set.freeze

  def language_dialog? = authenticated? && !impersonating? && current_user.language_step?

  def guessed_language = Locales.known?(current_user.locale.to_s) ? current_user.locale.to_s : I18n.locale.to_s

  def setup_strip?
    return false unless authenticated? && !impersonating?
    return false if current_user.language_step? || !current_user.setup_pending?

    SETUP_STRIP_QUIET.exclude?(controller_path) && SETUP_STRIP_QUIET.exclude?("#{controller_path}##{action_name}")
  end
end
