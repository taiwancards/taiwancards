# frozen_string_literal: true

module Huayu
  class StrokeBuild
    ROOT = AppData.reference_root.join("corpora/moe-strokes")
    SOURCE = ROOT.join("xml")
    LIST = ROOT.join("characters.json")
    TARGET = "dictionaries/moe_strokes/graphics.txt"
    UNREADABLE = [Nokogiri::XML::SyntaxError, ArgumentError, IndexError, TypeError, RangeError, EncodingError].freeze

    Result = Data.define(:written, :skipped)

    def initialize(source:, target:, io: $stdout)
      @source = Pathname(source)
      @target = Pathname(target)
      @io = io
    end

    def call
      tally = {written: 0, skipped: 0}
      lines = files.filter_map do |code, file|
        outcome, line = convert(code, file)
        tally[outcome] += 1
        line
      end

      write(lines)
      Result.new(**tally)
    end

    private

    def files
      @source.glob("*.xml").map { |file| [code(file), file] }.sort_by { |code, file|
        [code || Float::INFINITY, file.basename.to_s]
      }
    end

    def code(file)
      stem = file.basename(".xml").to_s
      code = stem.to_i(16)
      code if format("%04x", code) == stem
    end

    def convert(code, file)
      return skip(file, "not named by a lowercase hex code point") if code.nil?

      record = StrokeConversion.new.call(code.chr(Encoding::UTF_8), StrokeSource.call(file.read))
      [:written, JSON.generate(record)]
    rescue *UNREADABLE => e
      skip(file, "#{e.class}: #{e.message}")
    end

    def skip(file, reason)
      @io.puts("skipped #{file.basename}: #{reason}")
      [:skipped, nil]
    end

    def write(lines)
      @target.dirname.mkpath
      staging = @target.sub_ext(".tmp")
      staging.write(lines.map { |line| "#{line}\n" }.join)
      staging.rename(@target)
    end
  end
end
