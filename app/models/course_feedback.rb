# frozen_string_literal: true

class CourseFeedback < ApplicationRecord
  REPORT_LIMIT = 1000

  belongs_to :user

  enum :rating, {clear: 0, partly: 1, unclear: 2}, validate: {allow_nil: true}

  validates :slug, presence: true
  validates :report, length: {maximum: REPORT_LIMIT}

  normalizes :report, with: -> (text) { text.strip.presence }

  def self.keep(user:, slug:, rating: nil, report: nil)
    row = find_or_initialize_by(user:, slug:)
    row.rating = rating if rating
    row.report = report unless report.nil?
    row.save!
    row
  rescue ActiveRecord::RecordNotUnique
    retry
  end
end
