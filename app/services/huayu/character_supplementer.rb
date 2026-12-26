# frozen_string_literal: true

module Huayu
  class CharacterSupplementer
    HAN = /\p{Han}/
    SOURCE = "corpus"
    STROKE_SOURCE = "MOE 筆順"

    def initialize(io: $stdout, list: StrokeBuild::LIST, readings: nil)
      @io = io
      @list = Pathname(list)
      @readings = readings || CharacterReadings.new(io:)
    end

    def call
      known = Lexeme.where(kind: :character).pluck(:text).to_set
      used, rejected = split(*characters_in_use, known)
      listed = unlisted(known)
      rejected -= listed
      missing = (used | listed).sort

      adopt_existing_without_set
      base = next_index
      created = missing.each_with_index.map do |text, offset|
        Lexeme.create!(
          kind: :character,
          text: text,
          sources: [(SOURCE if used.include?(text)), (STROKE_SOURCE if listed.include?(text))].compact,
          data: {"moe_index" => base + offset, "char_set" => "補遺"}
        )
      end

      @readings.call(Lexeme.where(id: created.map(&:id))) if created.any?

      @io.puts(
        "characters supplemented: #{missing.length}#{" (#{missing.join})" if missing.any?}"
      )
      @io.puts("from the Ministry stroke list: #{listed.length} (#{listed.join})") if listed.any?
      if rejected.any?
        @io.puts(
          "rejected as simplified: #{rejected.length} (#{rejected.join}) — corpus leakage"
        )
      end

      missing.length
    end

    def drift? = orphans.any? || ministry_orphans.any?

    private

    ORPHANS = <<~SQL.squish
      SELECT DISTINCT c FROM (
        SELECT regexp_split_to_table(text, '') AS c
        FROM lexemes WHERE kind IN (:kinds)
      ) used
      WHERE c ~ '[一-鿿㐀-䶿𠀀-𯨟]'
        AND NOT EXISTS (SELECT 1 FROM lexemes k WHERE k.kind = :character AND k.text = used.c)
    SQL
    private_constant :ORPHANS

    def orphans
      @orphans ||= Lexeme.connection.select_values(
        Lexeme.sanitize_sql_array(
          [ORPHANS, {kinds: [Lexeme.kinds[:word], Lexeme.kinds[:collocation]], character: Lexeme.kinds[:character]}]
        )
      )
    end

    def ministry_characters
      @ministry_characters ||= @list.file? ? JSON.parse(@list.read).map(&:first).uniq : []
    end

    def unlisted(known) = ministry_characters.reject { |char| known.include?(char) }.sort

    def ministry_orphans = unlisted(Lexeme.where(kind: :character, text: ministry_characters).pluck(:text).to_set)

    def characters_in_use
      trusted = Set.new
      raw = Set.new
      Lexeme
        .where(kind: %i[word collocation sentence])
        .select(:id, :text, :kind)
        .find_each(batch_size: 5_000) do |lexeme|
          (lexeme.sentence? ? raw : trusted).merge(lexeme.text.scan(HAN))
        end

      [trusted.to_a, raw.to_a]
    end

    def split(trusted, raw, known)
      simplified = Huayu::SimpToTrad.table
      missing = []
      rejected = []

      trusted.each do |char|
        canonical = canonical_form(char)
        missing << canonical if canonical && known.exclude?(canonical)
      end

      raw.each do |char|
        canonical = canonical_form(char)
        next if canonical.nil? || known.include?(canonical) || missing.include?(canonical)

        (simplified.key?(canonical) ? rejected : missing) << canonical
      end

      [missing.uniq.sort, rejected.uniq.sort]
    end

    def canonical_form(char)
      canonical = char.unicode_normalize(:nfkc)
      canonical.match?(HAN) ? canonical : nil
    end

    def adopt_existing_without_set
      Lexeme
        .where(kind: :character)
        .where("NOT (data ? 'char_set')")
        .find_each do |lexeme|
          lexeme.data = lexeme.data.merge("char_set" => "補遺")
          lexeme.save!
        end
    end

    def next_index
      current = Lexeme
        .where(kind: :character)
        .maximum(Arel.sql("(data->>'moe_index')::int"))
      [current.to_i, 0].max + 1
    end
  end
end
