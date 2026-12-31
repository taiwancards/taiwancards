# frozen_string_literal: true

class ExerciseAnswer < ApplicationRecord
  belongs_to :user

  enum :source, {grammar: 0, word_pair: 1, course: 2}, validate: true

  validates :slug, :task, :answered_at, presence: true
  validates :correct, inclusion: {in: [true, false]}

  scope :owned_by, -> (user) { where(user:) }
  scope :wrong, -> { where(correct: false) }

  def self.record(user:, source:, slug:, answers:)
    now = Time.current
    rows = answers.map { |task, correct| {user_id: user.id, source:, slug:, task:, correct:, answered_at: now} }
    upsert_all(rows, unique_by: %i[user_id source slug task]) if rows.any?
  end

  def self.lesson_for(source, slug)
    case source
    when "grammar"
      Huayu::GrammarLessons.find(slug)
    when "word_pair"
      Huayu::WordPairs.find(slug)
    when "course"
      Huayu::CourseLessons.find(slug)
    end
  end

  def lesson = self.class.lesson_for(source, slug)
end
