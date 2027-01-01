# frozen_string_literal: true

module Admitting
  extend ActiveSupport::Concern

  private

  def admit(user, created:)
    user.update!(signup_from: signup_source) if created
    return_path = take_return_path
    guest_test = session.delete(PlacementTestsController::GUEST_TEST)
    reset_session
    start_new_session_for(user)
    PlacementTest.adopt(guest_test, user)
    if created
      session[:fresh_account] = true
      Onboarding::Entry.admit(user, door: Onboarding::Entry.door_behind(return_path))
    end

    notice = t(created ? "auth.signed_up" : "auth.signed_in", locale: user.locale)
    redirect_to(return_path || desk_path(locale: user.locale), notice:)
  end

  def signup_source
    path = [session[:return_to], referring_path].find { |candidate| own_path?(candidate) }
    path && StoredPath.clip(Locales.strip(path.split("?").first), PageView::PATH_LIMIT)
  end
end
