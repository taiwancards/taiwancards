# frozen_string_literal: true

class PlacementTest < ApplicationRecord
  GUEST_LIFETIME = 1.day
  UNKNOWN = "unknown"

  belongs_to :user, optional: true

  enum :status, {in_progress: 0, finished: 1, applied: 2, estimated: 3, refining: 4}, prefix: :status

  scope :guest, -> { where(user_id: nil) }
  scope :unfinished, -> { where(status: %i[in_progress estimated refining]) }

  def self.sweep_guests = guest.where(updated_at: ...GUEST_LIFETIME.ago).delete_all

  def self.adopt(id, user)
    return if id.blank?

    test = guest.find_by(id:)
    return if test.nil?

    test.update!(user:)
  end

  def asking? = status_in_progress? || status_refining?

  def stage = status_in_progress? || status_estimated? ? 1 : 2

  def refined? = profile["stage"].to_i == 2

  def answered_count = Array(asked).length

  def answer(item_id, choice)
    item = pending
    return false unless asking? && item.present? && item_id.to_s == item["id"].to_s

    unknown = choice.to_s == UNKNOWN
    correct = !unknown && choice.to_s.match?(/\A\d+\z/) && choice.to_i == item["answer"].to_i
    self.asked = Array(asked) + [answer_row(item, correct, unknown)]
    self.pending = {}
    true
  end

  def advance(bank)
    skip = []

    loop do
      step = plan.next_step(skip:)
      case step.action
      when :estimate
        return provisional
      when :finish
        return conclude
      end

      item = bank.item_for(axis: step.axis, grade: step.grade, exclude_ids: asked_lexeme_ids, exclude_keys: asked_keys)
      return assign_attributes(pending: item, current_grade: item["grade"]) if item

      skip << step.axis
      self.profile = profile.merge("closed" => closed_axes | [step.axis])
    end
  end

  def start_from_zero = conclude({"stage" => 1, "grade" => 0, "suggested" => 0})

  def refine(bank)
    return false unless status_estimated?

    self.status = :refining
    advance(bank)
    true
  end

  def settle
    return false unless status_estimated?

    conclude
    true
  end

  def plan = Placement::Plan.new(intake_result, asked, stage:, closed: closed_axes)

  def intake_result = Placement::Intake.call(intake.fetch("answers", {}))

  def progress = plan.progress

  def closed_axes = Array(profile["closed"])

  def estimate_grade = profile["grade"].to_i

  def suggested_grade = profile.fetch("suggested", result_grade).to_i

  def skills
    measured = profile.fetch("skills", {})
    Placement::Plan::SKILLS.keys.filter_map { |name| [name, measured[name]] if measured[name] }.to_h
  end

  def side(name) = profile.dig("sides", name)

  def position = profile["position"].to_f

  def diagnostics = profile.fetch("diagnostics", {})

  private

  def answer_row(item, correct, unknown)
    {
      "id" => item["id"],
      "axis" => item["axis"],
      "grade" => item["grade"],
      "guess" => unknown ? 0.0 : item["guess"],
      "correct" => correct,
      "unknown" => unknown,
      "lexeme_id" => item["lexeme_id"],
      "stage" => stage
    }
  end

  def asked_lexeme_ids = Array(asked).filter_map { |row| row["lexeme_id"] }

  def asked_keys = Array(asked).filter_map { |row| row["id"] }

  def provisional
    current = plan
    outcome = current.outcome
    return conclude(outcome) if current.beginner?

    assign_attributes(
      status: :estimated,
      pending: {},
      current_grade: nil,
      profile: outcome.merge("closed" => closed_axes)
    )
  end

  def conclude(outcome = plan.outcome)
    assign_attributes(
      status: :finished,
      pending: {},
      current_grade: nil,
      result_grade: outcome["grade"],
      profile: outcome
    )
  end
end
