# frozen_string_literal: true

class ResearchContact < ApplicationRecord
  NAME_LIMIT = 100
  EMAIL_LIMIT = 254

  attribute :created_on, :date, default: -> { Date.current }

  normalizes :name, with: -> (name) { name.to_s.squish.presence }
  normalizes :email, with: -> (email) { email.to_s.strip.presence }

  validates :edition, inclusion: {in: ResearchParticipant::EDITIONS}
  validates :name, length: {maximum: NAME_LIMIT}
  validates :name, presence: true, if: :credit?
  validates :email, length: {maximum: EMAIL_LIMIT}
  validates :email, presence: true, format: {with: URI::MailTo::EMAIL_REGEXP}, if: :results?
  validate :wants_something

  def self.from(given, edition:)
    given = given.respond_to?(:to_unsafe_h) ? given.to_unsafe_h : given.to_h.with_indifferent_access
    credit = given["credit"] == true
    results = given["results"] == true
    new(
      edition:,
      credit:,
      results:,
      name: (given["name"].to_s.first(NAME_LIMIT + 1) if credit),
      email: (given["email"].to_s.first(EMAIL_LIMIT + 1) if results)
    )
  end

  def self.credits = where(credit: true).distinct.order(:name).pluck(:name)

  def self.recipients = where(results: true).distinct.order(:email).pluck(:email)

  private

  def wants_something
    errors.add(:base, :blank) unless credit? || results?
  end
end
