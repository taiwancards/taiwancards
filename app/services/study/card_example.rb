# frozen_string_literal: true

module Study
  module CardExample
    MIN_HAN = 6
    TRANSLATED = "coalesce(btrim(lexemes.meanings ->> %s), '') <> ''"
    IN_LOCALE = format(TRANSLATED, ":key")
    IN_FALLBACK = format(TRANSLATED, ":fallback")
    ORDER = "(#{IN_LOCALE}) DESC, " \
      "(coalesce(sentence_profiles.han_length, 0) >= :min_han) DESC, " \
      "#{SentenceProfile::LEVEL_SQL} ASC NULLS LAST, " \
      "sentence_words.gdex DESC, " \
      "lexemes.id ASC".freeze

    module_function

    def for(lexeme, user:, locale: I18n.locale)
      key = Locales.key(locale)

      Lexeme
        .where(kind: :sentence)
        .visible_to(user)
        .joins("JOIN sentence_words ON sentence_words.sentence_id = lexemes.id")
        .where(sentence_words: {lexeme_id: lexeme.id})
        .left_joins(:sentence_profile)
        .where("#{IN_LOCALE} OR #{IN_FALLBACK}", key:, fallback: fallback_key(locale))
        .order(Arel.sql(Lexeme.sanitize_sql_array([ORDER, {key:, min_han: MIN_HAN}])))
        .first
    end

    def fallback_key(locale)
      Locales::OWN_SENTENCES_ONLY.include?(locale.to_s) ? "" : Locales::DEFAULT
    end
  end
end
