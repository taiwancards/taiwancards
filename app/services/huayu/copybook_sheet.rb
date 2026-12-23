# frozen_string_literal: true

module Huayu
  class CopybookSheet
    HAN = /\p{Han}/
    SOUND = /[\p{Bopomofo}•]/
    UNREAD = "•"
    ALTERNATIVES = " / "
    LEVELS = (1..7)
    TEXT_LIMIT = 200
    PER_SHEET = 30

    Entry = Data.define(:text, :zhuyin, :strokes)

    def initialize(level: nil, deck: nil, text: nil, part: 1)
      @level = level
      @deck = deck
      @text = text.to_s.strip.first(TEXT_LIMIT)
      @part = part.to_i
    end

    def entries
      @entries ||= readings.slice(*shown).map do |char, zhuyin|
        Entry.new(text: char, zhuyin:, strokes: JSON.parse(StrokeData.raw(char)).fetch("strokes"))
      end
    end

    def missing = characters - drawn

    def total = drawn.size

    def part = @part.clamp(1, parts.size.clamp(1, nil))

    def parts
      @parts ||= drawn.each_slice(PER_SHEET).with_index.map { |chars, index|
        first = (index * PER_SHEET) + 1
        first..(first + chars.size - 1)
      }
    end

    private

    def shown = drawn.each_slice(PER_SHEET).to_a.fetch(part - 1, [])

    def drawn = @drawn ||= characters.select { |char| StrokeData.has?(char) }

    def characters = @characters ||= source.map(&:first).uniq

    def source
      @source ||= if @text.present?
        typed
      elsif @deck
        collected
      else
        listed
      end
    end

    def typed
      line = SentenceReadings.new.call([@text])[@text]
      aligned(@text, SpokenTones.base(line&.zhuyin))
    end

    def collected
      @deck
        .lexemes
        .pluck(:text, :readings)
        .flat_map { |text, readings| aligned(text, first(readings.to_h["zhuyin"])) }
    end

    def listed
      ContentCache
        .fetch("copybook", "level", @level) { CharacterSheet.new(level: @level).characters }
        .map { |char| [char, nil] }
    end

    def aligned(text, zhuyin)
      chars = text.scan(HAN)
      syllables = zhuyin.to_s.split.grep(SOUND)
      syllables = [] unless syllables.size == chars.size
      chars.zip(syllables)
    end

    def readings
      @readings ||= begin
        context = source.reverse.to_h
        lexemes = Lexeme.where(kind: :character, text: shown).index_by(&:text)
        shown.to_h do |char|
          own = taught[char] || first(lexemes[char]&.readings.to_h["zhuyin"])
          [char, chosen(context[char], own)]
        end
      end
    end

    def chosen(spoken, own)
      return own if spoken.nil? || spoken == UNREAD

      weakened = spoken.start_with?(ReadingQuery::NEUTRAL) &&
        ReadingForms.plain_zhuyin(spoken) == ReadingForms.plain_zhuyin(own)
      weakened ? own : spoken
    end

    def taught
      @taught ||= ContentCache.fetch("copybook", "taught") do
        CharacterSheet.levels.reverse.flat_map { |level| CharacterSheet.new(level:).rows }.to_h { |row|
          [row.text, row.main.zhuyin]
        }
      end
    end

    def first(value) = value.to_s.split(ALTERNATIVES).first.to_s.strip
  end
end
