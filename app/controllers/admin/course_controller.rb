# frozen_string_literal: true

module Admin
  class CourseController < ApplicationController
    include Paginated

    before_action :require_admin

    PER_PAGE = 60

    def index
      @learner = User.find_by(id: numeric_id(params[:user]))
      @log = Admin::CourseLog.new(user: @learner)
      @events = paginate(@log.events, per_page: PER_PAGE).first.to_a
    end
  end
end
