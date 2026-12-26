# frozen_string_literal: true

module Scans
  class Retention
    TEXT_RULES = %i[kept deleted].freeze

    attr_reader :fingerprint_for, :text_rule, :text_for

    def initialize(fingerprint_for:, text_rule:, text_for: nil)
      raise ArgumentError, "unknown text rule #{text_rule}" unless TEXT_RULES.include?(text_rule)
      raise ArgumentError, "a deleted text needs a lifetime" if text_rule == :deleted && text_for.nil?

      @fingerprint_for = fingerprint_for
      @text_rule = text_rule
      @text_for = text_for
    end

    def texts_kept? = text_rule == :kept

    def fingerprint_hours = fingerprint_for.in_hours.to_i

    def purge(now: Time.current)
      Scan
        .where(created_at: ...(now - fingerprint_for))
        .where
        .not(client_digest: nil)
        .update_all(client_digest: nil, updated_at: now)
      purge_texts(now) unless texts_kept?
    end

    private

    def purge_texts(now)
      Scan
        .where(created_at: ...(now - text_for))
        .where("scans.text IS NOT NULL OR scans.edited_text IS NOT NULL")
        .update_all(text: nil, edited_text: nil, changed_chars: [], updated_at: now)
    end
  end
end
