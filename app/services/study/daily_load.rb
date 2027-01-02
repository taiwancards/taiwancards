# frozen_string_literal: true

module Study
  class DailyLoad
    SOFT_MULTIPLE = 2

    def initialize(user = Current.user, now: Time.current, preferences: nil, desk: nil)
      @user = user
      @now = now
      @desk = desk
      @preferences = preferences || Study::Preferences.for(user)
    end

    def quota
      @quota ||= begin
        limit = @preferences.daily_new_limit
        wanted = limit.zero? || plan.nil? ? limit : [Study::PlanCalculator.new(plan).daily_new_quota, limit].max
        overloaded? ? wanted.ceildiv(2) : wanted
      end
    end

    def reviews_today = answered.first

    def review_limit = @preferences.daily_review_limit

    def repeats_today = answered.last

    def reviews_left = [review_limit - repeats_today, 0].max

    def reviews_reached? = reviews_left.zero?

    def overloaded?
      return @overloaded if defined?(@overloaded)

      @overloaded = @user.is_a?(User) && desk.own_due_count > review_limit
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

    def answered
      @answered ||= LexemeReview.where(user: @user, reviewed_at: today).pick(
        Arel.sql("COUNT(*)"),
        Arel.sql("COUNT(*) FILTER (WHERE state_before = ?)", LexemeMemory.states.fetch("review"))
      )
    end

    def desk = @desk ||= TodayDesk.new(@user, now: @now, preferences: @preferences)

    def plan
      return @plan if defined?(@plan)

      @plan = @user.is_a?(User) ? StudyPlan.find_by(user: @user) : nil
    end

    def today
      @today ||= @now.in_time_zone.all_day
    end
  end
end
