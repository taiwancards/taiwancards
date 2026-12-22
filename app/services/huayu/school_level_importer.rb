# frozen_string_literal: true

module Huayu
  class SchoolLevelImporter
    PATH = AppData.path("huayu/school_levels.json")
    HAN = /\A\p{Han}+\z/
    KINDS = %i[character word collocation].freeze
    GRADE_SOURCE = /\ATBCL \d\z/
    LEVEL_KEYS = %w[tbcl_grade tbcl_band tbcl_level tbcl_extended].freeze

    def initialize(path: PATH)
      @path = Pathname(path)
    end

    def call
      return {error: "missing #{@path}"} unless @path.exist?

      counts = Hash.new(0)
      listed = with_spellings(listed_rows(counts))

      listed.each do |(kind, text), rows|
        headline = rows.min_by.with_index { |row, index| [grade_of(row), index] }
        grade = grade_of(headline)
        lexeme = entry(kind, text)
        created = lexeme.new_record?
        if created && rows.all? { |row| row["variant_of"] }
          counts[:variants_without_entry] += 1
          next
        end

        fill_reading(lexeme, headline)
        lexeme.data = lexeme
          .data
          .merge(
            "tbcl_grade" => grade,
            "tbcl_band" => headline["level"].to_s[/\A(\p{Han}+)/, 1],
            "tbcl_level" => headline["level"],
            "tbcl_extended" => rows.all? { |row| row["appendix"] } || nil
          )
          .compact
        lexeme.sources = lexeme.sources.grep_v(GRADE_SOURCE)
        lexeme.add_source("TBCL #{grade}")
        lexeme.save! if lexeme.changed?

        counts[created ? :created : :updated] += 1
        counts[:"grade_#{grade}"] += 1
      end

      counts[:withdrawn] = withdraw(listed.keys.to_set)
      counts
    end

    private

    def listed_rows(counts)
      JSON.parse(@path.read).each_with_object({}) do |row, memo|
        text = row["traditional"].to_s.strip
        next if text.blank? || !text.match?(HAN)

        if ChinaGuard.marker?(text)
          counts[:china_skipped] += 1
          next
        end

        kind = (row["source"] == "hanzi" || text.length == 1) ? :character : :word
        (memo[[kind, text]] ||= []) << row
      end
    end

    def with_spellings(listed)
      spellings = VariantForms.new(user: nil)
      shared = {}
      listed.each do |(kind, text), rows|
        next unless kind == :word

        (spellings.spellings(text) - [text]).each do |spelling|
          next if listed.key?([kind, spelling])

          (shared[[kind, spelling]] ||= []).concat(rows.map { |row| row.merge("variant_of" => text) })
        end
      end

      listed.merge(shared)
    end

    def entry(kind, text)
      return Lexeme.find_or_initialize_by(kind: :character, text:) if kind == :character

      Lexeme.where(kind: Lexeme::DICTIONARY_KINDS, text:).order(:kind).first || Lexeme.new(kind: :word, text:)
    end

    def grade_of(row) = row["level"].to_s[/第(\d)/, 1].to_i

    def fill_reading(lexeme, row)
      return unless row["pinyin"].present? && replace_reading?(lexeme.readings["pinyin"], row["pinyin"])

      zhuyin = row["zhuyin"].presence || Huayu::Zhuyin.from_pinyin(row["pinyin"])
      lexeme.readings = lexeme.readings.merge("pinyin" => row["pinyin"], "zhuyin" => zhuyin).compact_blank
    end

    def withdraw(listed)
      withdrawn = 0
      graded = Lexeme
        .where(kind: KINDS)
        .where(
          "jsonb_exists(data, 'tbcl_grade') OR EXISTS (SELECT 1 FROM jsonb_array_elements_text(sources) AS source WHERE source ~ '^TBCL [0-9]$')"
        )

      graded.find_each do |lexeme|
        next if listed.include?([lexeme.character? ? :character : :word, lexeme.text])

        lexeme.data = lexeme.data.except(*LEVEL_KEYS)
        lexeme.sources = lexeme.sources.grep_v(GRADE_SOURCE)
        next unless lexeme.changed?

        lexeme.save!
        withdrawn += 1
      end

      withdrawn
    end

    def replace_reading?(current, fresh)
      return true if current.blank?

      plain = -> (value) { value.to_s.unicode_normalize(:nfd).gsub(/[^a-z]/i, "") }
      truncated = plain.call(current)
      truncated.present? && truncated != plain.call(fresh) && plain.call(fresh).start_with?(truncated)
    end
  end
end
