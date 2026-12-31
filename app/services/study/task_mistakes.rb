# frozen_string_literal: true

module Study
  class TaskMistakes
    SHOWN = 30

    Entry = Data.define(:source, :lesson, :task)

    def initialize(user)
      @user = user
    end

    def shown = entries.first(SHOWN)

    def count = entries.size

    def any? = entries.any?

    private

    def entries
      @entries ||= ExerciseAnswer.owned_by(@user).wrong.order(answered_at: :desc, id: :desc).filter_map do |answer|
        lesson = answer.lesson
        task = lesson&.tasks&.find { |row| row.key == answer.task }
        Entry.new(source: answer.source, lesson:, task:) if task
      end
    end
  end
end
