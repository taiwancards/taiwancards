# frozen_string_literal: true

module Scans
  class Allowance
    def initialize(user, day: Scan.learner_day(user))
      @user = user
      @day = day
    end

    def limited? = !@user.admin?

    def remaining
      return unless limited?

      @remaining ||= Scan.remaining(@user, day: @day)
    end

    def none_left? = limited? && remaining.zero?

    def exhausted?
      return false unless limited?

      none_left? || Scan.where(user: @user, day: @day).count >= Scan::ATTEMPTS
    end

    def label = (I18n.t("scan.remaining", count: remaining, daily: Scan::DAILY) if limited?)

    def to_h = limited? ? {remaining:, remaining_label: label} : {}
  end
end
