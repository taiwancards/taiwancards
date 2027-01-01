# frozen_string_literal: true

class RemindersController < ApplicationController
  allow_unauthenticated_access except: :enable
  skip_forgery_protection only: :run

  def run
    expected = ENV["REMINDERS_TOKEN"].to_s
    given = request.authorization.to_s.delete_prefix("Bearer ")
    return head(:unauthorized) if expected.empty? || !ActiveSupport::SecurityUtils.secure_compare(given, expected)

    render(
      json: {
        queued: Reminders::Dispatch.new.call.size,
        newsletters_resumed: Newsletters::Dispatch.resume,
        scan_watch: watch_scans,
        sign_in_codes_pruned: SignInCode.prune
      }
    )
  end

  def enable
    current_user.mailing_source = "prompt"
    current_user.update!(reminders: true)
    redirect_to(referring_path || desk_path, notice: t("reminders.session.enabled"))
  end

  private

  def watch_scans
    ScanWatchJob.perform_later
    true
  rescue StandardError
    false
  end
end
