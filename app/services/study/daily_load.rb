# frozen_string_literal: true

module Study
  class DailyLoad
    SOFT_MULTIPLE = 2

    def initialize(user = Current.user, now: Time.current, preferences: nil)
      @user = user
      @now = now
      @preferences = preferences || Study::Preferences.for(user)
    end

    def quota
      @quota ||= begin
        limit = @preferences.daily_new_limit
        limit.zero? || plan.nil? ? limit : [Study::PlanCalculator.new(plan).daily_new_quota, limit].max
      end
    end

    def reviews_today
      @reviews_today ||= LexemeReview.where(user: @user, reviewed_at: today).count
    end

    def new_today
      @new_today ||= LexemeReview
        .first_ever
        .where(user: @user, reviewed_at: today)
        .distinct
        .count(:lexeme_id)
    end

    def remaining = [quota - new_today, 0].max

    def multiple = quota.positive? ? new_today / quota : 0

    def reached? = multiple.positive?

    def overreaching? = multiple >= SOFT_MULTIPLE

    private

    def plan
      return @plan if defined?(@plan)

      @plan = @user.is_a?(User) ? StudyPlan.find_by(user: @user) : nil
    end

    def today
      @today ||= @now.in_time_zone.beginning_of_day..@now.in_time_zone.end_of_day
    end
  end
end
