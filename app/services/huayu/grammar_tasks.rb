# frozen_string_literal: true

module Huayu
  class GrammarTasks
    DATA = JsonData.new("huayu/grammar_tasks.json", default: {}, watch: true)

    class << self
      def for_lesson(lesson)
        Array(DATA.value[lesson.slug]).filter_map do |task|
          example = lesson.examples.find { |row| row.zh == task["zh"] }
          exercise_from(task, example) if example
        end
      end

      private

      def exercise_from(task, example)
        options = Textbook::Exercise.shuffle([task["gap"], *task["wrong"]], task["zh"]) { false }
        CourseLessons::Exercise.new(
          kind: "cloze",
          zh: task["zh"].sub(task["gap"], CourseTasks::BLANK),
          gloss: Locales::STORED.index_with { |key| example.public_send(key) },
          options:,
          answer: options.index(task["gap"]),
          chunks: [],
          order: [],
          pairs: []
        )
      end
    end
  end
end
