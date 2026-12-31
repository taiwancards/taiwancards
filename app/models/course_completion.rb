# frozen_string_literal: true

class CourseCompletion < ApplicationRecord
  VERDICTS = {"true" => true, "false" => false}.freeze

  belongs_to :user

  validates :slug, presence: true

  scope :owned_by, -> (user) { where(user:) }
  scope :finished, -> { where.not(completed_at: nil) }
  scope :started, -> { where(completed_at: nil) }
  scope :of_course, -> { where(slug: Huayu::CourseLessons.completion_slugs) }

  def self.record(user:, slug:, score:, total:)
    row = find_or_initialize_by(user:, slug:)
    row.score = [row.score.to_i, score.to_i].max
    row.total = total.to_i
    row.completed_at ||= Time.current
    row.save!
    row
  end

  def self.progress(user:, lesson:, tab:, answers:)
    row = find_or_create_by!(user:, slug: lesson.slug)
    row.with_lock { row.answer_with(lesson, tab:, answers:) unless row.finished? }
    row
  rescue ActiveRecord::RecordNotUnique
    retry
  end

  def finished? = completed_at.present?

  def lesson_answers(lesson)
    keys = lesson.task_keys.to_set
    answers.to_h.select { |key, value| keys.include?(key) && [true, false].include?(value) }
  end

  def answer_with(lesson, tab:, answers:)
    stored = lesson_answers(lesson)
    fresh = Hash(answers)
      .to_h { |key, value| [key.to_s, VERDICTS[value.to_s]] }
      .slice(*lesson.task_keys)
      .compact
      .except(*stored.keys)
    kept = stored.merge(fresh)

    self.tab = tab.to_s.presence_in(Huayu::CourseLessons::TABS) || self.tab
    self.score = kept.count { |_key, right| right }
    self.answers = kept
    if lesson.counts?(kept)
      self.total = kept.size
      self.completed_at = Time.current
    else
      self.total = lesson.task_count
    end

    changed? ? save! : touch
    ExerciseAnswer.record(user:, source: :course, slug:, answers: fresh)
  end

  def ratio
    return 0.0 if total.to_i.zero?

    score.to_f / total
  end
end
