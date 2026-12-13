# frozen_string_literal: true

module ResearchVisit
  extend ActiveSupport::Concern

  included do
    allow_unauthenticated_access
    skip_forgery_protection
    skip_after_action :track_activity
    skip_after_action :allow_shared_caching
    prepend_before_action :answer_without_a_session
    after_action :keep_out_of_shared_caches
  end

  private

  def any_browser? = true

  def answer_without_a_session
    request.session_options[:skip] = true
  end

  def keep_out_of_shared_caches
    response.headers["Cache-Control"] = "no-store"
  end

  def refuse_while_paused
    head(:service_unavailable) unless Research::Turnstile.configured?
  end

  def edition = params.fetch(:edition)

  def participant = @participant ||= ResearchParticipant.find_by!(token: params[:token].to_s, edition:)

  def refuse_too_fast = head(:too_many_requests)
end
