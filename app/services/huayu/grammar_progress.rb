# frozen_string_literal: true

module Huayu
  class GrammarProgress
    def initialize(user)
      @user = user
      @states = {}
    end

    def state(lesson) = @states.fetch(lesson.slug) { @states[lesson.slug] = state_of(lesson) }

    def done(lessons) = lessons.count { |lesson| state(lesson) == :done }

    private

    def state_of(lesson)
      given = answers[lesson.slug]
      return nil if given.nil?

      verdicts = lesson.tasks.map { |task| given[task.key] }
      return nil if verdicts.all?(&:nil?)

      verdicts.all? ? :done : :started
    end

    def answers
      @answers ||= ExerciseAnswer
        .owned_by(@user)
        .grammar
        .pluck(:slug, :task, :correct)
        .group_by(&:first)
        .transform_values { |rows| rows.to_h { |_slug, task, correct| [task, correct] } }
    end
  end
end
