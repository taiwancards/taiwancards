# frozen_string_literal: true

module NextStepHelper
  def next_step_path(step)
    case step.kind
    when "starter"
      starter_lesson_path(step.subject)
    when "lesson"
      course_lesson_path(step.subject)
    when "graded"
      graded_path
    when "grammar"
      grammar_path(level: step.subject)
    when "decks"
      study_path(mode: "decks")
    when "practice"
      study_path(mode: "collection", collection_id: step.subject)
    when "add_words"
      new_desk_path
    else
      study_path(mode: "today")
    end
  end

  def next_step_title(step) = t("next_step.#{step.kind}.title")

  def next_step_body(step) = t("next_step.#{step.kind}.body")
end
