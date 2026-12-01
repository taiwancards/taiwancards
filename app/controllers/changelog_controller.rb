# frozen_string_literal: true

class ChangelogController < ApplicationController
  allow_unauthenticated_access only: :index
  publicly_cacheable only: :index
  skip_after_action :track_activity, only: %i[news seen]

  def index
    @releases = changelog.released
    changelog.mark_seen(current_user) if authenticated?
  end

  def news
    @releases = changelog.announce_to?(current_user) ? changelog.released : []
    render(layout: false)
  end

  def seen
    changelog.mark_seen(current_user, up_to: params[:version])
    head(:no_content)
  end

  private

  def changelog = Changelog.current
end
