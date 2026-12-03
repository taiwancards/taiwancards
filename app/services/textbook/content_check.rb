# frozen_string_literal: true

module Textbook
  class ContentCheck
    TEXT_KINDS = %w[dialogue passage].freeze
    SECTION_KINDS = %w[function structure negation question usage extra life].freeze
    ESTABLISHED_LATIN = /KTV|ATM|MRT|(?<=\d)\s?k?m(?![A-Za-z])/
    LATIN = /[A-Za-z]/
    MANDARIN_KEYS = %w[zh bank tiles decoys accept words].freeze
    MIN_TILES = 2
    MIN_PAIRS = 3

    Problem = Data.define(:id, :rule) do
      def to_s = "#{id}: #{rule}"
    end

    def initialize(data)
      @data = data.to_h
      @problems = []
    end

    def call
      check_ids
      check_texts
      Array(@data["vocabulary_notes"]).each_with_index do |note, index|
        pair(note, "vocabulary_notes[#{index}]")
        lines(note["examples"], "vocabulary_notes[#{index}].examples")
      end

      lines(@data["extra_vocabulary"], "extra_vocabulary")
      check_grammar
      Array(@data["culture"]).each_with_index { |culture, index| lines(culture["terms"], "culture[#{index}].terms") }
      Array(@data["workbook"]).each { |group| check_group(group) }
      check_latin(@data, "lesson")
      @problems
    end

    private

    def problem(id, rule) = @problems << Problem.new(id:, rule:)

    def check_ids
      ids = Array(@data["texts"]).map { |text| text["id"] } +
        Array(@data["grammar"]).map { |point| point["id"] } +
        groups.map { |group| group["id"] }
      ids.each { |id| problem("lesson", "an id is missing") if id.blank? }
      ids.compact_blank.tally.each { |id, count| problem(id, "id is used #{count} times") if count > 1 }
    end

    def groups = Array(@data["grammar"]).flat_map { |point| Array(point["groups"]) } + Array(@data["workbook"])

    def check_texts
      Array(@data["texts"]).each do |text|
        id = text["id"]
        problem(id, "unknown text kind #{text["kind"].inspect}") unless TEXT_KINDS.include?(text["kind"])
        lines(text["lines"], id)
        lines(text["notes"], "#{id}.notes")
      end
    end

    def check_grammar
      Array(@data["grammar"]).each do |point|
        Array(point["sections"]).each_with_index do |section, index|
          where = "#{point["id"]}.sections[#{index}]"
          unless SECTION_KINDS.include?(section["kind"])
            problem(where, "unknown section kind #{section["kind"].inspect}")
          end

          lines(section["examples"], "#{where}.examples")
        end

        Array(point["groups"]).each { |group| check_group(group) }
      end
    end

    def check_group(group)
      id = group["id"]
      lines(group.dig("passage", "lines"), "#{id}.passage")
      Array(group["exercises"]).each_with_index do |exercise, index|
        where = "#{id}.exercises[#{index}]"
        kind = exercise["kind"]
        next problem(where, "unknown exercise kind #{kind.inspect}") unless Exercise::KINDS.include?(kind)

        send(:"check_#{kind}", exercise, where, group)
      end
    end

    def check_cloze(exercise, where, _group)
      lines(exercise["lines"], where)
      texts = Array(exercise["lines"]).map { |line| line["zh"].to_s }
      texts.each { |text| Cloze.problems(text).each { |rule| problem(where, "cloze has #{rule} in #{text}") } }
      return unless texts.all? { |text| Cloze.problems(text).empty? }

      answers = texts.flat_map { |text| Cloze.answers(text) }
      problem(where, "cloze has no gap") if answers.empty?
      missing = answers.tally.filter_map do |answer, count|
        answer if count > Array(exercise["bank"]).count(answer)
      end

      problem(where, "gap answers missing from the bank: #{missing.join(", ")}") if missing.any?
    end

    def check_order(exercise, where, _group)
      pair(exercise["prompt"], "#{where}.prompt") if exercise["prompt"]
      tiles = Array(exercise["tiles"])
      problem(where, "order needs at least #{MIN_TILES} tiles") if tiles.size < MIN_TILES
      Array(exercise["accept"]).each do |sentence|
        unless arrangement?(sentence.to_s, tiles)
          problem(where, "accepted sentence #{sentence} is not the tiles in another order")
        end
      end

      (Array(exercise["decoys"]) & tiles).each { |decoy| problem(where, "decoy #{decoy} equals a tile") }
    end

    def check_pair(exercise, where, _group)
      pairs = Array(exercise["pairs"])
      problem(where, "pair needs at least #{MIN_PAIRS} pairs") if pairs.size < MIN_PAIRS
      pairs.each_with_index do |row, index|
        pair(row["left"], "#{where}.pairs[#{index}].left")
        pair(row["right"], "#{where}.pairs[#{index}].right")
      end

      %w[left right].each do |side|
        texts = pairs.map { |row| row.dig(side, "zh") }
        problem(where, "pair has repeated #{side}.zh") if texts.uniq.size < texts.size
      end
    end

    def check_truth(exercise, where, group)
      pair(exercise, where)
      problem(where, "truth answer is not a boolean") unless [true, false].include?(exercise["answer"])
      problem(where, "truth needs a passage in its group") if Array(group.dig("passage", "lines")).empty?
    end

    def check_open(exercise, where, _group)
      pair(exercise["prompt"], "#{where}.prompt")
      lines(exercise.dig("sample", "lines"), "#{where}.sample")
    end

    def lines(rows, where)
      Array(rows).each_with_index { |row, index| pair(row, "#{where}[#{index}]") }
    end

    def pair(row, where)
      row = row.is_a?(Hash) ? row : {}
      missing = %w[zh ru].reject { |key| row[key].is_a?(String) && row[key].strip.present? }
      problem(where, "#{missing.join(" and ")} is missing") if missing.any?
    end

    def arrangement?(sentence, tiles)
      return sentence.empty? if tiles.empty?

      tiles.uniq.any? do |tile|
        sentence.start_with?(tile) &&
          arrangement?(sentence.delete_prefix(tile), tiles.dup.tap { |rest| rest.delete_at(rest.index(tile)) })
      end
    end

    def check_latin(node, where, key = nil)
      case node
      when Hash
        node.each { |name, value| check_latin(value, where_for(node, where), name) }
      when Array
        node.each { |value| check_latin(value, where, key) }
      when String
        return unless MANDARIN_KEYS.include?(key) && node.gsub(ESTABLISHED_LATIN, "").match?(LATIN)

        problem(where, "Latin letters in Mandarin: #{node}")
      end
    end

    def where_for(node, where) = node["id"].presence || where
  end
end
