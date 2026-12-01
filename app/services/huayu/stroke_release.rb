# frozen_string_literal: true

module Huayu
  class StrokeRelease
    DATA = "data"
    BULK = "graphics.jsonl"
    INDEX = "index.json"
    RETIRED = "review.json"

    Result = Data.define(:characters, :removed)

    class Mismatch < StandardError
    end

    def initialize(target:, source: StrokeData::PATH, list: StrokeBuild::LIST)
      @target = Pathname(target)
      @source = Pathname(source)
      @list = Pathname(list)
    end

    def call
      records = @source.each_line.map { |line| JSON.parse(line) }
      counts = records.to_h { |record| [record.fetch("character"), record.fetch("strokes").size] }
      listed = JSON.parse(@list.read)
      match!(counts, listed.map(&:first))

      folder = @target.join(DATA)
      folder.mkpath

      written = records.map do |record|
        file = folder.join("#{record.fetch("character")}.json")
        file.write(JSON.generate(record.slice("strokes", "medians")))
        file
      end

      stale = folder.glob("*.json") - written
      stale.each(&:delete)

      FileUtils.cp(@source, @target.join(BULK))
      @target.join(INDEX).write(index(listed, counts))
      @target.join(RETIRED).then { |retired| retired.delete if retired.exist? }

      Result.new(characters: records.size, removed: stale.size)
    end

    private

    def match!(counts, characters)
      twice = characters.tally.select { |_char, times| times > 1 }.keys
      unlisted = counts.keys - characters
      missing = characters - counts.keys
      return if twice.empty? && unlisted.empty? && missing.empty?

      problems = {
        "listed more than once" => twice,
        "in the stroke file but not in the Ministry list" => unlisted,
        "in the Ministry list but not in the stroke file" => missing
      }
      raise(
        Mismatch,
        problems
          .reject { |_label, chars| chars.empty? }
          .map { |label, chars| "#{label}: #{chars.join(" ")}" }
          .join("; ")
      )
    end

    def index(listed, counts)
      rows = listed.map do |char, moe|
        "  #{JSON.generate(char)}: {\"strokes\": #{counts.fetch(char)}, \"moe\": #{JSON.generate(moe)}}"
      end

      "{\n#{rows.join(",\n")}\n}\n"
    end
  end
end
