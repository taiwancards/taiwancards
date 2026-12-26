# frozen_string_literal: true

module Textbook
  module Exercise
    KINDS = %w[cloze order pair truth open].freeze
    ATTEMPTS = 50

    Line = LessonContent::Line

    Cloze = Data.define(:lines, :bank, :note) do
      def kind = "cloze"

      def checked? = true

      def answers = lines.flat_map { |line| Textbook::Cloze.answers(line.zh) }

      def offsets
        lines.map { |line| Textbook::Cloze.answers(line.zh).size }.reduce([0]) { |sums, size|
          sums << (sums.last + size)
        }
      end
    end

    Order = Data.define(:prompt, :tiles, :decoys, :accept, :tail, :ru, :note, :seed) do
      def kind = "order"

      def checked? = true

      def sentence = "#{tiles.join}#{tail}"

      def shuffled
        pool = tiles + decoys
        Exercise.shuffle(pool, seed) { |order| solved?(order.first(tiles.size).join) }
      end

      def solved?(text) = text == tiles.join || accept.include?(text)
    end

    Pair = Data.define(:pairs, :note, :seed) do
      def kind = "pair"

      def checked? = true

      def right_order = Exercise.shuffle((0...pairs.size).to_a, seed) { |order| order == order.sort }
    end

    Truth = Data.define(:zh, :ru, :answer, :note) do
      def kind = "truth"

      def checked? = true
    end

    Open = Data.define(:prompt, :words, :patterns, :sample, :note) do
      def kind = "open"

      def checked? = false
    end

    module_function

    def from(row, seed:)
      row = row.to_h
      note = row["note"].presence
      case row["kind"]
      when "cloze"
        Cloze.new(lines: Line.all(row["lines"]), bank: Array(row["bank"]), note:)
      when "order"
        Order.new(
          prompt: (Line.from(row["prompt"]) if row["prompt"].present?),
          tiles: Array(row["tiles"]),
          decoys: Array(row["decoys"]),
          accept: Array(row["accept"]),
          tail: row["tail"].to_s,
          ru: row["ru"].to_s,
          note:,
          seed:
        )
      when "pair"
        Pair.new(
          pairs: Array(row["pairs"]).map { |pair| [Line.from(pair["left"]), Line.from(pair["right"])] },
          note:,
          seed:
        )
      when "truth"
        Truth.new(zh: row["zh"].to_s, ru: row["ru"].to_s, answer: row["answer"] == true, note:)
      when "open"
        Open.new(
          prompt: Line.from(row["prompt"]),
          words: Array(row.dig("hints", "words")),
          patterns: Array(row.dig("hints", "patterns")),
          sample: Line.all(row.dig("sample", "lines")),
          note:
        )
      else
        raise ArgumentError, "unknown exercise kind #{row["kind"].inspect}"
      end
    end

    def shuffle(items, seed)
      random = Random.new(Zlib.crc32(seed.to_s))
      shuffled = items
      ATTEMPTS.times do
        shuffled = items.shuffle(random:)
        return shuffled unless yield(shuffled)
      end

      items.reverse
    end
  end
end
