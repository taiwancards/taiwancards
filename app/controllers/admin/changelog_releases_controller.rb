# frozen_string_literal: true

module Admin
  class ChangelogReleasesController < ApplicationController
    STEPS = %w[save publish unpublish preview].freeze
    TEXT_FIELDS = Locales::STORED.to_h { |key| [key, ChangelogRelease::FIELDS.map(&:to_sym)] }.freeze

    before_action :require_admin
    before_action :set_release, except: %i[index new create]

    def index
      @releases = ChangelogRelease.newest_first(ChangelogRelease.all.to_a)
    end

    def new
      @release = ChangelogRelease.new(released_on: Date.current)
    end

    def create
      @release = ChangelogRelease.new(release_params)
      commit
    end

    def edit
    end

    def update
      @release.assign_attributes(release_params)
      commit
    end

    def destroy
      if @release.destroy
        redirect_to(admin_changelog_releases_path, notice: t("changelog.admin.notice_deleted"))
      else
        redirect_to(edit_admin_changelog_release_path(@release), alert: t("changelog.admin.locked"))
      end
    end

    def preview
      @language = params[:lang].presence_in(ChangelogRelease::LANGUAGES) || I18n.locale.to_s
      @releases = ChangelogRelease.newest_first([@release, *ChangelogRelease.published.where.not(id: @release.id)])
    end

    private

    def set_release
      @release = ChangelogRelease.find(params[:id])
    end

    def release_params
      params.expect(changelog_release: [:version, :released_on, :announce, texts: TEXT_FIELDS])
    end

    def step = params[:step].presence_in(STEPS) || "save"

    def commit
      live_before = @release.status_in_database == "published"
      saved = case step
      when "publish"
        @release.publish
      when "unpublish"
        @release.unpublish
      else
        @release.save
      end

      return render(@release.persisted? ? :edit : :new, status: :unprocessable_content) unless saved

      refresh_history if (live_before || @release.published?) && @release.saved_changes?
      warn_below_newest if step == "publish"
      redirect_to(after_commit_path, notice: t("changelog.admin.notice_#{step}"))
    end

    def after_commit_path
      step == "preview" ? preview_admin_changelog_release_path(@release) : edit_admin_changelog_release_path(@release)
    end

    def warn_below_newest
      newest = ChangelogRelease.newest_first(ChangelogRelease.published.where.not(id: @release.id).to_a).first
      return unless newest && newest.gem_version > @release.gem_version

      flash[:alert] = t("changelog.admin.below_newest", version: @release.version, newest: newest.version)
    end

    def refresh_history
      return if ChangelogEdge.new(base: ENV["APP_URL"].presence || request.base_url).purge

      flash[:alert] = t("changelog.admin.edge_stale") if Render::Cloudflare.configured?
    end
  end
end
