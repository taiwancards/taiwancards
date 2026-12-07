# frozen_string_literal: true

module Reminders
  class Letter
    def self.current_lesson(user)
      resume = Huayu::CourseProgress.new(user).resume
      resume if resume&.current?
    end

    def initialize(delivery)
      @delivery = delivery
    end

    def key = "reminders.mail.#{@delivery.trigger}"

    def vars = {count: @delivery.count, minutes: Schedule.minutes(@delivery.count)}

    def welcome? = @delivery.trigger == Schedule::WELCOME

    def subject = lead || I18n.t("#{key}.subject", **vars)

    def button = lesson ? I18n.t("reminders.mail.lesson.button") : I18n.t("#{key}.button", **vars)

    def lesson
      return @lesson if defined?(@lesson)

      @lesson = welcome? ? nil : self.class.current_lesson(@delivery.user)
    end

    def lead
      return nil if lesson.nil?

      named = {number: lesson.lesson.number, title: lesson.lesson.heading(I18n.locale)}
      return I18n.t("reminders.mail.lesson.lead_bare", **named) unless lesson.left.positive?

      I18n.t("reminders.mail.lesson.lead", count: lesson.left, **named)
    end

    def summary
      I18n.with_locale(@delivery.locale) do
        main = welcome? ? I18n.t("#{key}.features").map { |feature| feature[:title] }.join(", ") : body
        [subject.sub(/[.!?…]\z/, ""), main].join(". ")
      end
    end

    private

    def body = Array.wrap(I18n.t("#{key}.body", **vars)).join(" ")
  end
end
