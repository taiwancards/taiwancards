# frozen_string_literal: true

module Reminders
  class Dispatch
    include Rails.application.routes.url_helpers

    def self.welcome(user)
      return [] unless user.language_chosen?
      return [] unless user.reminders? && user.verified? && !Setting.instance.reminders_paused?
      return [] if user.created_at < Schedule.welcome_window.ago
      return [] if ReminderDelivery.exists?(user:, trigger: Schedule::WELCOME)

      new.call([Planner::Plan.new(user:, trigger: Schedule::WELCOME, count: 0)])
    end

    def initialize(now: Time.current)
      @now = now
    end

    def call(plans = nil)
      return [] unless MailSettings.ready?

      (plans || Planner.new(now: @now).call).first(MailQuota.left(@now)).map do |plan|
        delivery = ReminderDelivery.create!(
          user: plan.user,
          trigger: plan.trigger,
          count: plan.count,
          path: target(plan),
          locale: plan.user.locale
        )
        ReminderDeliveryJob.perform_later(delivery.id)
        delivery
      end
    end

    private

    def target(plan)
      if plan.trigger != Schedule::WELCOME && (resume = Letter.current_lesson(plan.user))
        return course_lesson_path(resume.lesson, anchor: resume.tab, locale: plan.user.locale)
      end

      if Schedule.card_triggers.include?(plan.trigger)
        return study_path(mode: "daily", size: plan.count, locale: plan.user.locale)
      end

      desk_path(locale: plan.user.locale)
    end
  end
end
