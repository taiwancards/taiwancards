# frozen_string_literal: true

module ExerciseAnswersHelper
  def answer_log(source, lesson)
    return {} unless authenticated?

    {
      "controller" => "answer-log",
      "action" => "course-task:done->answer-log#record cloze:done->answer-log#record",
      "answer-log-url-value" => exercise_answers_path,
      "answer-log-source-value" => source,
      "answer-log-slug-value" => lesson.slug
    }
  end

  def exercise_explainer(entry)
    case entry.source
    when "word_pair"
      entry.lesson.method(:explain)
    when "course"
      Huayu::CourseExplainer.new([entry.lesson])
    end
  end

  def exercise_source_link(entry)
    lesson = entry.lesson
    case entry.source
    when "grammar"
      [t("nav.grammar"), lesson.title(I18n.locale), grammar_lesson_path(lesson.slug)]
    when "word_pair"
      [t("word_pairs.title"), lesson.title, word_pair_path(lesson)]
    when "course"
      [course_lesson_number(lesson), lesson.heading(I18n.locale), course_lesson_path(lesson)]
    end
  end
end
