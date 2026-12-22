# frozen_string_literal: true

module Admin
  class ReviewsController < ApplicationController
    include Paginated

    before_action :require_admin

    PER_PAGE = 7

    def index
      @log = Admin::ReviewLog.new(learner:, from: day(params[:from]), to: day(params[:to]), facet: params[:facet])
      days, = paginate(@log.days, per_page: PER_PAGE, total: @log.day_count)
      @result = @log.load(days)
      @learners = Admin::ReviewLog.learners
      @deleted_reviews = Admin::ReviewLog.deleted_reviews?
      @lesson_feedback = Admin::LessonFeedback.new
    end

    private

    def learner
      return Admin::ReviewLog::DELETED if params[:user] == Admin::ReviewLog::DELETED

      User.find_by(id: numeric_id(params[:user]))
    end

    def day(value)
      Date.iso8601(value.to_s)
    rescue Date::Error
      nil
    end
  end
end
