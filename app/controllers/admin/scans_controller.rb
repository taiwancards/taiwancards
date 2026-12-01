# frozen_string_literal: true

module Admin
  class ScansController < ApplicationController
    include ScanKeyGuard
    include Paginated

    TEXTS_PER_PAGE = 50
    QUERY_LIMIT = 100

    def index
      Scan.purge_expired unless impersonating?
      @days = params[:days].to_i.presence_in(Admin::ScanUsage::WINDOWS) || Admin::ScanUsage::WINDOWS.first
      @usage = Admin::ScanUsage.new(days: @days)
    end

    def texts
      @user = User.find_by(id: numeric_id(params[:user_id]))
      @query = params[:q].to_s.strip.first(QUERY_LIMIT)
      @edited = params[:edited] == "1"
      scans, = paginate(archive, per_page: TEXTS_PER_PAGE)
      @scans = scans.includes(:user).order(created_at: :desc, id: :desc).to_a
    end

    def terms
      @days = Admin::ScanTerms.window(params[:days])
      @terms = Admin::ScanTerms.new(days: @days)
      @reread = Scans::Reread.status
    end

    def reread
      key = Scans::Reread.start! ? "started" : "busy"
      redirect_to(
        admin_scan_terms_path(days: params[:days]),
        notice: t("scan.admin.terms.reread.#{key}"),
        status: :see_other
      )
    end

    def candidates
      days = Admin::ScanTerms.window(params[:days])
      send_data(
        Admin::ScanTerms.new(days:).candidates_tsv,
        filename: "scan-candidates-#{days || "all"}-#{Date.current.iso8601}.tsv",
        type: "text/tab-separated-values; charset=utf-8"
      )
    end

    def reopen
      count = Scans::Incidents.reopen
      redirect_to(admin_scans_path, notice: t("scan.admin.key.reopened", count:), status: :see_other)
    end

    private

    def archive
      scope = Scan.readable
      scope = scope.where(user: @user) if @user
      scope = scope.where.not(edited_text: nil) if @edited
      return scope if @query.empty?

      pattern = "%#{Scan.sanitize_sql_like(@query)}%"
      scope.where("scans.text ILIKE :pattern OR scans.edited_text ILIKE :pattern", pattern:)
    end
  end
end
