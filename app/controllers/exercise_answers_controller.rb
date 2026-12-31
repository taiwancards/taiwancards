# frozen_string_literal: true

class ExerciseAnswersController < ApplicationController
  def create
    source, slug, task, correct = params.expect(:source, :slug, :task, :correct)
    lesson = ExerciseAnswer.lesson_for(source, slug)
    raise ActiveRecord::RecordNotFound unless lesson&.tasks&.any? { |row| row.key == task }

    ExerciseAnswer.record(user: current_user, source:, slug: lesson.slug, answers: {task => correct})
    head(:no_content)
  end
end
