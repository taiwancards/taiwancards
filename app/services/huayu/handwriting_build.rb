# frozen_string_literal: true

require "open3"

module Huayu
  class HandwritingBuild
    SOURCE = StrokeData::PATH
    TARGET = "hanzilookup-moe.json"
    SCRIPT = Pathname(__dir__).join("handwriting_analysis.js")
    CANVAS = 256
    BOX = 1024.0
    BASELINE = 900
    LIMITS = [255, 255, 15, 15].freeze

    Result = Data.define(:characters, :substrokes)

    class Failure < StandardError
    end

    def self.analyze(drawings)
      output, error, status = Open3.capture3(ENV.fetch("BUN", "bun"), SCRIPT.to_s, stdin_data: JSON.generate(drawings))
      raise Failure, "handwriting analysis failed: #{error.strip}" unless status.success?

      JSON.parse(output)
    rescue Errno::ENOENT
      raise Failure, "handwriting analysis needs bun on the PATH or in BUN"
    end

    def initialize(source:, target:, analyzer: self.class.method(:analyze))
      @source = Pathname(source)
      @target = Pathname(target)
      @analyzer = analyzer
    end

    def call
      drawings = read
      analyzed = @analyzer.call(drawings)
      entries = drawings.zip(analyzed).map { |drawing, result| entry(drawing, result) }
      write(pack(entries))
      Result.new(characters: entries.size, substrokes: entries.sum { |entry| entry[:substrokes].size })
    end

    private

    def read
      @source.each_line.map do |line|
        record = JSON.parse(line)
        [record.fetch("character"), record.fetch("medians").map { |median| median.map { |point| canvas(point) } }]
      end
    end

    def canvas((x, y))
      [(x * CANVAS / BOX).round, ((BASELINE - y) * CANVAS / BOX).round]
    end

    def entry((character, strokes), result)
      name, analyzed = result
      raise Failure, "analysis out of order at #{character}" unless name == character && analyzed.size == strokes.size

      substrokes = analyzed.flatten(1)
      substrokes.each do |values|
        next if values.zip(LIMITS).all? { |value, limit| value.is_a?(Integer) && value.between?(0, limit) }

        raise Failure, "substroke of #{character} out of range: #{values.inspect}"
      end

      {character:, strokes: strokes.size, substrokes:}
    end

    def pack(entries)
      offset = 0
      bytes = []
      chars = entries.sort_by { |entry| [entry[:strokes], entry[:character].ord] }.map do |entry|
        row = [entry[:character], entry[:strokes], entry[:substrokes].size, offset]
        entry[:substrokes].each { |direction, length, x, y| bytes.push(direction, length, (x << 4) | y) }
        offset += entry[:substrokes].size * 3
        row
      end

      {"chars" => chars, "substrokes" => Base64.strict_encode64(bytes.pack("C*"))}
    end

    def write(data)
      @target.dirname.mkpath
      staging = @target.sub_ext(".tmp")
      staging.write(JSON.generate(data))
      staging.rename(@target)
    end
  end
end
