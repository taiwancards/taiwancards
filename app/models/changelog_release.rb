# frozen_string_literal: true

class ChangelogRelease < ApplicationRecord
  LANGUAGES = Locales::ALL
  VERSION = /\A\d+(?:\.\d+)*\z/
  FIELDS = %w[heading items].freeze

  enum(:status, {draft: "draft", published: "published"}, default: "draft", validate: true)

  normalizes :version, with: -> (version) { version.to_s.strip }

  before_validation :tidy_texts
  before_destroy :keep_published

  validates :version, presence: true, format: {with: VERSION, allow_blank: true}
  validates :released_on, presence: true
  validates :announce, inclusion: {in: [true, false]}
  validate :version_is_free
  validate :version_kept_while_published
  validate :every_language_written, if: :published?

  def self.newest_first(releases) = releases.sort_by(&:gem_version).reverse

  def gem_version = Gem::Version.new(version.to_s.match?(VERSION) ? version : "0")

  def heading(locale = I18n.locale) = text(locale)["heading"].to_s.strip.presence

  def items(locale = I18n.locale) = text(locale)["items"].to_s.lines.map(&:strip).reject(&:empty?)

  def items_text(locale) = text(locale)["items"].to_s

  def written?(locale) = items(locale).any?

  def missing_languages = LANGUAGES.reject { |locale| written?(locale) }

  def complete? = missing_languages.empty?

  def publish
    return save if published?

    self.status = :published
    self.published_at = Time.current
    return true if save

    self.status = :draft
    self.published_at = nil
    false
  end

  def unpublish
    return save if draft?

    self.status = :draft
    self.published_at = nil
    save
  end

  private

  def text(locale) = texts.to_h.fetch(Locales.key(locale), {})

  def tidy_texts
    given = texts.to_h
    self.texts = Locales::STORED.each_with_object({}) do |key, tidy|
      fields = given.fetch(key, {}).to_h.slice(*FIELDS).transform_values { |value| tidy_lines(value) }.compact_blank
      tidy[key] = fields if fields.any?
    end
  end

  def tidy_lines(value) = value.to_s.gsub("\r\n", "\n").lines.map(&:rstrip).join("\n").strip

  def version_is_free
    return unless version.to_s.match?(VERSION)

    taken = self.class.where.not(id:).pluck(:version).any? { |other| Gem::Version.new(other) == gem_version }
    errors.add(:version, :taken) if taken
  end

  def version_kept_while_published
    return unless status_in_database == "published" && will_save_change_to_version?

    errors.add(:version, :locked)
  end

  def every_language_written
    missing = missing_languages
    return if missing.empty?

    errors.add(:base, :incomplete, languages: missing.map { |locale| I18n.t("locales.#{locale}") }.join(", "))
  end

  def keep_published
    return unless published?

    errors.add(:base, :published)
    throw(:abort)
  end
end
