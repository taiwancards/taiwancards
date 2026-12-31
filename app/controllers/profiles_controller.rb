# frozen_string_literal: true

class ProfilesController < ApplicationController
  MAX_IMPORT_BYTES = 20.megabytes

  before_action :set_user

  def show; end

  def display; end

  def fonts; end

  def level
    redirect_to(profile_path(anchor: "level"), status: :moved_permanently)
  end

  def backup
    @memory_count = current_user.lexeme_memories.count
    @review_count = current_user.lexeme_reviews.count
  end

  def update
    tab = params[:tab].presence_in(ProfilesHelper::TABS) || "show"
    grade = current_user.level_grade

    if current_user.update(profile_params)
      reseat_known_words(from: grade)
      return head(:no_content) if params[:inline].present?

      redirect_to(helpers.profile_tab_path(tab), notice: t("auth.profile_saved"))
    else
      return head(:unprocessable_content) if params[:inline].present?

      render(tab, status: :unprocessable_content)
    end
  end

  def export
    data = Progress::Export.new(current_user).call
    send_data(
      JSON.pretty_generate(data),
      filename: "taiwancards-progress-#{Time.current.strftime("%Y%m%d")}.json",
      type: "application/json"
    )
  end

  def import
    file = params[:file]
    return redirect_to(profile_path, alert: t("auth.import_no_file")) if file.blank?
    return redirect_to(profile_path, alert: t("auth.import_bad")) if oversized?(file)

    json = JSON.parse(file.read)
    return redirect_to(profile_path, alert: t("auth.import_bad")) unless json.is_a?(Hash)

    result = Progress::Import.new(current_user).call(json)
    redirect_to(profile_path, notice: t("auth.import_done", **result))
  rescue JSON::ParserError, ActiveRecord::RecordInvalid
    redirect_to(profile_path, alert: t("auth.import_bad"))
  end

  def reset
    current_user.lexeme_reviews.delete_all
    current_user.lexeme_memories.delete_all
    current_user.placement_tests.destroy_all
    current_user.study_plans.destroy_all
    PronunciationAttempt.owned_by(current_user).delete_all
    PronunciationRecording.owned_by(current_user).delete_all
    current_user.syllable_skills.delete_all
    current_user.exercise_answers.delete_all
    current_user.update!(prefs: current_user.prefs.slice(*User::KEPT_ON_RESET))

    redirect_to(profile_path, notice: t("auth.reset_done"))
  end

  def destroy
    user = current_user
    terminate_session
    user.destroy!

    redirect_to(root_path, notice: t("auth.account_deleted"))
  end

  def drive_backup
    return redirect_to(profile_backup_path, alert: t("auth.drive_needs_consent")) unless current_user.drive_linked?

    name = Progress::DriveBackup.new(current_user).save
    redirect_to(profile_backup_path, notice: t("auth.drive_saved", name:))
  rescue Google::DriveClient::Error => e
    redirect_to(profile_backup_path, alert: t("auth.drive_error", message: e.message))
  end

  def drive_restore
    return redirect_to(profile_backup_path, alert: t("auth.drive_needs_consent")) unless current_user.drive_linked?

    result = Progress::DriveBackup.new(current_user).restore
    redirect_to(profile_backup_path, notice: t("auth.import_done", **result))
  rescue Google::DriveClient::Error => e
    redirect_to(profile_backup_path, alert: t("auth.drive_error", message: e.message))
  end

  private

  def oversized?(file)
    !file.respond_to?(:read) || file.size > MAX_IMPORT_BYTES
  end

  def reseat_known_words(from:)
    grade = current_user.level_grade
    Placement::Seeder.new(current_user).reseat(grade) if grade != from
  end

  def set_user
    @user = current_user
  end

  def profile_params
    params.expect(
      user: [
        :name,
        :locale,
        :zhuyin_position,
        :text_direction,
        :han_font,
        :level,
        :newsletter,
        :reminders,
        {mobile_tabs: []},
        {reminder_schedule: [:mode, :hour, {days: []}]}
      ]
    )
  end
end
