# frozen_string_literal: true

module Huayu
  class GlossOverrideEnricher
    PATH = AppData.path("huayu/gloss_overrides.json")

    LANGUAGES = %w[en ru].freeze
    OWNED_ELSEWHERE = %i[measure_word radical particle grammar pointer].freeze

    def initialize(path: PATH, curated: CuratedGlosses.new)
      @path = Pathname(path)
      @curated = curated
    end

    def call
      return {en: 0, ru: 0, replaced_en: 0, replaced_ru: 0} unless @path.exist?

      overrides = JSON.parse(@path.read)
      counts = {en: 0, ru: 0, replaced_en: 0, replaced_ru: 0}

      overrides.each_slice(500) do |slice|
        texts = slice.to_h
        Lexeme.where(text: texts.keys).where.not(kind: OWNED_ELSEWHERE).find_each do |lexeme|
          data = texts[lexeme.text]
          meanings = lexeme.meanings.dup

          LANGUAGES.each do |locale|
            fresh = data[locale].to_s.strip
            next if fresh.empty?
            next if owned_by_a_page?(lexeme, locale)
            next if lexeme.page_gloss?(locale, fresh)

            current = meanings[locale].to_s.strip
            next if current == fresh
            next if current.present? && !data["replace"]

            meanings[locale] = fresh
            counts[current.empty? ? locale.to_sym : :"replaced_#{locale}"] += 1
          end

          lexeme.update!(meanings:) if meanings != lexeme.meanings
        end
      end

      counts
    end

    private

    def owned_by_a_page?(lexeme, locale)
      lexeme.dictionary_kind? && !lexeme.page_side? && @curated.owns?(lexeme.text, locale)
    end
  end
end
