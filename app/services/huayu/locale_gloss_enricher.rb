# frozen_string_literal: true

module Huayu
  class LocaleGlossEnricher
    OWNED_ELSEWHERE = %i[sentence measure_word radical particle grammar pointer].freeze

    def self.path_for(locale) = AppData.path("huayu/#{Locales.key(locale)}_glosses.json")

    def initialize(locale:, path: self.class.path_for(locale), curated: CuratedGlosses.new)
      @key = Locales.key(locale)
      @path = Pathname(path)
      @curated = curated
    end

    def call
      return {error: "missing #{@path}"} unless @path.exist?

      store = JSON.parse(@path.read)
      glosses = store.fetch("lexemes", {})
      lexemes = fill_lexemes(glosses)
      senses = fill_senses(store.fetch("senses", {}), glosses)
      radicals = fill_radicals(store.fetch("radicals", {}))
      {glosses: glosses.size, lexemes:, senses:, radicals:}
    end

    private

    def scope(texts) = Lexeme.where(text: texts).where.not(kind: OWNED_ELSEWHERE)

    def fill_lexemes(glosses)
      written = 0
      glosses.keys.each_slice(500) do |texts|
        scope(texts).find_each do |lexeme|
          fresh = (page_gloss(lexeme) || glosses[lexeme.text]).to_s.strip
          next if fresh.empty? || lexeme.meanings[@key] == fresh
          next if lexeme.page_gloss?(@key, fresh)

          lexeme.update!(meanings: lexeme.meanings.merge(@key => fresh))
          written += 1
        end
      end

      written
    end

    def fill_senses(by_text, glosses)
      texts = (by_text.keys + glosses.keys).uniq
      rows = scope(texts).pluck(:id, :text, Arel.sql(Lexeme.page_gloss_sql(@key)))
      ids = rows.to_h { |id, text, _page| [id, text] }
      paged = rows.to_h { |id, _text, page| [id, page.to_s.strip.presence] }
      senses = LexemeSense.where(lexeme_id: ids.keys).pluck(:id, :lexeme_id, :gloss_zh, :meanings).group_by(&:second)

      rows = senses.flat_map do |lexeme_id, rows_for|
        text = ids[lexeme_id]
        wanted = by_text.fetch(text, {})
        cleaned = wanted.to_h { |zh, value| [ConcisedMarkup.definition(zh), value] }
        rows_for.filter_map do |id, _lexeme_id, gloss_zh, stored|
          fresh = wanted[gloss_zh].presence ||
            (cleaned[ConcisedMarkup.definition(gloss_zh)].presence if gloss_zh.present?) ||
            (glosses[text].presence if rows_for.one?)
          next if fresh.blank? || stored[@key] == fresh
          next if rows_for.one? && paged[lexeme_id] == fresh.strip

          [id, stored.merge(@key => fresh.strip)]
        end
      end

      Bulk.patch(target: "lexeme_senses", columns: {"meanings" => "jsonb"}, rows:)
    end

    def fill_radicals(names)
      written = 0
      Lexeme.where(kind: :radical, text: names.keys).find_each do |radical|
        fresh = names[radical.text].to_s.strip
        next if fresh.empty? || radical.meanings[@key] == fresh

        radical.update!(meanings: radical.meanings.merge(@key => fresh))
        written += 1
      end

      written
    end

    def page_gloss(lexeme)
      return nil unless lexeme.dictionary_kind?
      return nil if lexeme.page_side?

      @curated.gloss(lexeme.text, @key)
    end
  end
end
