# frozen_string_literal: true

module Huayu
  class CalligraphyWords
    KINDS = [*Lexeme::DICTIONARY_KINDS, :character].freeze

    Word = Data.define(:text, :zhuyin, :pinyin, :gloss) do
      def character? = text.size == 1
    end

    def initialize(terms, locale: I18n.locale)
      @terms = terms.uniq
      @locale = locale
    end

    def call
      return {} if @terms.empty?

      rows.transform_values { |fields| Word.new(**fields) }
    end

    private

    def rows
      ContentCache.fetch("calligraphy", "words", @locale, Digest::SHA256.hexdigest(@terms.join(" "))) do
        found = Lexeme.visible_to(nil).where(text: @terms, kind: KINDS).sort_by { |lexeme| rank(lexeme) }
        found.uniq(&:text).to_h { |lexeme| [lexeme.text, fields(lexeme)] }
      end
    end

    def rank(lexeme)
      expected = lexeme.character? == (lexeme.text.size == 1)
      [expected ? 0 : 1, KINDS.index(lexeme.kind.to_sym)]
    end

    def fields(lexeme)
      reading = lexeme.spoken_set.first.to_h
      {
        text: lexeme.text,
        zhuyin: reading["zhuyin"].to_s,
        pinyin: lexeme.spelled_pinyin(reading).to_s,
        gloss: lexeme.meaning(@locale).to_s
      }
    end
  end
end
