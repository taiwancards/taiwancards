# frozen_string_literal: true

module Huayu
  class ExampleSentences
    ORDER = "(coalesce(btrim(lexemes.meanings ->> ?), '') <> '') DESC, " \
      "(coalesce(btrim(lexemes.meanings ->> 'en'), '') <> '' " \
      "AND coalesce(btrim(lexemes.meanings ->> 'ru'), '') <> '') DESC, " \
      "jsonb_exists(lexemes.data, 'audio') DESC, " \
      "sentence_profiles.difficulty ASC NULLS LAST, " \
      "sentence_words.gdex DESC, " \
      "lexemes.id ASC"

    TWIN_KINDS = %i[word character].freeze

    class << self
      def for_entry(lexeme, user:, limit:, locale: I18n.locale)
        own = self.for(lexeme, user:, limit:, locale:)
        twin = own.empty? ? twin_of(lexeme, user) : nil
        twin ? self.for(twin, user:, limit:, locale:) : own
      end

      def twin_of(lexeme, user)
        return nil unless lexeme.text.to_s.length == 1 && TWIN_KINDS.include?(lexeme.kind.to_sym)

        Lexeme.visible_to(user).where(kind: TWIN_KINDS - [lexeme.kind.to_sym], text: lexeme.text).first
      end

      def translated?(sentence, locale: I18n.locale) = sentence.meanings[Locales.key(locale)].to_s.strip.present?

      def translated_first(sentences, locale: I18n.locale)
        sentences.partition { |sentence| translated?(sentence, locale:) }.flatten
      end

      def readable(sentences, locale: I18n.locale)
        sentences.select { |sentence| translated?(sentence, locale:) }.presence || sentences
      end

      def for(lexemes, user:, limit:, locale: I18n.locale)
        Lexeme
          .where(kind: :sentence)
          .visible_to(user)
          .joins("JOIN sentence_words ON sentence_words.sentence_id = lexemes.id")
          .where(sentence_words: {lexeme_id: Array.wrap(lexemes).map(&:id)})
          .left_joins(:sentence_profile)
          .preload(:content_sources, :sentence_profile)
          .order(Arel.sql(Lexeme.sanitize_sql_array([ORDER, Locales.key(locale)])))
          .limit(limit)
          .to_a
      end
    end
  end
end
