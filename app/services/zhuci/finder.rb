# frozen_string_literal: true

module Zhuci
  class Finder
    def self.call(text) = new.call(text)

    def self.for_lesson(slug) = new.for_lesson(slug)

    def self.for_heads(heads) = new.for_heads(heads)

    def self.forms(row) = row.key?("forms") ? Array(row["forms"]) : [row["text"]]

    def call(text)
      text = text.to_s
      return nil if text.blank?

      Lexeme.find_by(kind: :particle, text:) || by_variant(text)
    end

    def for_heads(heads)
      heads.filter_map { |head| call(head) }.reject { |particle| particle.data["by_head"] == false }
    end

    def for_lesson(slug)
      return Lexeme.none if slug.blank?

      Lexeme
        .where(kind: :particle)
        .where(
          "data ->> 'grammar' = :slug OR data -> 'senses' @> :senses",
          slug:,
          senses: [{"lessons" => [slug]}].to_json
        )
        .order(Arel.sql("(data ->> 'rank')::int"))
    end

    private

    def by_variant(text)
      Lexeme
        .where(kind: :particle)
        .where(
          "EXISTS (SELECT 1 FROM jsonb_array_elements(COALESCE(data -> 'variants', '[]'::jsonb)) AS variant " \
            "WHERE CASE WHEN variant ? 'forms' THEN variant -> 'forms' ? :text ELSE variant ->> 'text' = :text END)",
          text:
        )
        .order(Arel.sql("(data ->> 'rank')::int"))
        .first
    end
  end
end
