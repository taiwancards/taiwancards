# frozen_string_literal: true

module Huayu
  class ParticleImporter
    PATH = AppData.path("huayu/particles.json")
    SOURCE = "Mood particles"
    FAMILIES = ZhuciController::FAMILIES
    OWNED = %w[rank corpus family sole_sense grammar by_head variants force body warning senses examples].freeze

    Result = Data.define(:imported, :skipped, :dropped)
    Invalid = Class.new(StandardError)

    def initialize(path: PATH)
      @path = path
    end

    def call
      return Result.new(imported: 0, skipped: 0, dropped: 0) unless @path.exist?

      valid, invalid = entries.partition { |entry| valid?(entry) }
      sentences = usable_sentences(valid)
      problems = valid.flat_map { |entry| problems_in(entry, sentences) }
      raise Invalid, problems.join("\n") if problems.any?

      kept = valid.map { |entry| upsert(entry, sentences).id }
      dropped = Lexeme.where(kind: :particle).where.not(id: kept).destroy_all.size
      TextAnalyzer.reset_vocabulary! if dropped.positive? || kept.any?
      Result.new(imported: kept.size, skipped: invalid.size, dropped:)
    end

    private

    def entries
      JSON.parse(@path.read)
    end

    def valid?(entry)
      entry["text"].present? &&
        entry["pinyin"].present? &&
        entry["summary_en"].present? &&
        entry["rank"].to_i.positive? &&
        FAMILIES.include?(entry["family"].to_s)
    end

    def usable_sentences(entries)
      texts = entries.flat_map { |entry| Array(entry["examples"]).filter_map { |row| row["sentence"].presence } }.uniq
      return {} if texts.empty?

      rejected = SentenceRejectStore.texts
      Lexeme
        .visible_to(nil)
        .where(kind: :sentence, text: texts)
        .pluck(:text, :public_id)
        .reject { |text, _| rejected.include?(text) }
        .to_h
    end

    def problems_in(entry, sentences)
      keys = Array(entry["senses"]).map { |sense| sense["key"] }
      problems = []
      problems << "#{entry["text"]}: a sense key is used twice" if keys.uniq.size != keys.size
      Array(entry["examples"]).each do |row|
        label = "#{entry["text"]}: #{row["zh"]}"
        if (keys.any? || row["sense"].present?) && !keys.include?(row["sense"])
          problems << "#{label}: no sense #{row["sense"].inspect}"
        end

        if row.key?("place") && !ZhuciController::PLACES.key?(row["place"])
          problems << "#{label}: no place #{row["place"].inspect}"
        end

        sentence = row["sentence"]
        next if sentence.blank?

        problems << "#{label}: sentence #{sentence} is missing, hidden or rejected" unless sentences.key?(sentence)
        problems << "#{label}: shown text does not start with #{sentence}" unless row["zh"].to_s.start_with?(sentence)
      end

      problems
    end

    def upsert(entry, sentences)
      lexeme = Lexeme.find_or_initialize_by(kind: Lexeme.kinds[:particle], text: entry["text"])
      lexeme.readings = {"pinyin" => entry["pinyin"], "zhuyin" => entry["zhuyin"]}.compact_blank
      lexeme.meanings = localized(entry, "summary") || {}
      lexeme.data = lexeme.data.except(*OWNED).merge(metadata(entry, sentences))
      lexeme.add_source(SOURCE)
      lexeme.save! if lexeme.changed?
      lexeme
    end

    def metadata(entry, sentences)
      {
        "rank" => entry["rank"].to_i,
        "corpus" => entry["corpus"].to_i,
        "family" => entry["family"],
        "sole_sense" => entry.fetch("sole_sense", false),
        "grammar" => entry["grammar"].presence,
        "by_head" => entry["by_head"],
        "variants" => entry["variants"].presence,
        "force" => localized(entry, "force"),
        "body" => localized(entry, "body"),
        "warning" => localized(entry, "warning"),
        "senses" => entry["senses"].presence,
        "examples" => examples(entry, sentences).presence
      }.compact
    end

    def examples(entry, sentences)
      Array(entry["examples"]).map do |row|
        public_id = sentences[row["sentence"]]
        public_id ? row.merge("sentence_id" => public_id) : row
      end
    end

    def localized(entry, key)
      Locales::STORED.to_h { |stored| [stored, entry["#{key}_#{stored}"]] }.compact_blank.presence
    end
  end
end
