# frozen_string_literal: true

class Place < ApplicationRecord
  AREAS = %w[county township].freeze
  URBAN = %w[區 市].freeze
  MARKED = %w[free cued chained].freeze

  validates :text, :kind, :trust, presence: true

  scope :areas, -> { where(kind: AREAS) }
  scope :marked, -> { where(trust: MARKED) }
  scope(
    :named_like,
    -> (prefixes) {
      prefixes
        .map { |prefix| where("places.text LIKE ?", "#{sanitize_sql_like(prefix)}%") }
        .reduce(:or)
    }
  )

  def free? = trust == "free"

  def chained? = trust == "chained"

  def ward? = kind == "village" && text.end_with?("里") && township.to_s.end_with?(*URBAN)

  def locality = [county, township]
end
