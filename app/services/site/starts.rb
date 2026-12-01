# frozen_string_literal: true

module Site
  class Starts
    SECTIONS = %i[course exams graded grammar].freeze

    def count(section)
      case section
      when :course
        Huayu::CourseLessons.lessons.size
      when :exams
        Huayu::TocflPapers.published.size
      when :graded
        Graded::Library.all.size
      when :grammar
        Huayu::GrammarLessons.taught.size
      else
        raise ArgumentError, "unknown section #{section}"
      end
    end

    def first_named_lesson
      Huayu::CourseLessons.lessons.find { |lesson| lesson.lines.any? { |line| names_learner?(line.zh) } }
    end

    private

    def names_learner?(text)
      Huayu::CoursePersona.pieces(text).any? { |piece|
        piece.is_a?(Huayu::CoursePersona::Slot) && piece.name == "name"
      }
    end
  end
end
