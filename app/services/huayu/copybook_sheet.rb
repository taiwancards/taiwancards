# frozen_string_literal: true

module Huayu
  class CopybookSheet
    HAN = /\p{Han}/
    SOUND = /[\p{Bopomofo}•]/
    UNREAD = "•"
    ALTERNATIVES = " / "
    LEVELS = (1..7)
    TEXT_LIMIT = 200
    SAMPLE = "永"
    STANDARD = JsonData.new("huayu/moe4808.json", default: [])
    FONT_GAPS = {"seal" => %w[彞]}.freeze

    Entry = Data.define(:text, :zhuyin, :strokes)

    def self.scripts
      CopybookLayout::SCRIPTS.select { |script| Calligraphy::FONTS.exclude?(script) || printable?(script) }
    end

    def self.printable?(script)
      Calligraphy.font(script) && Calligraphy.label(script == "seal" ? "seal_general" : "clerical_font")
    end

    private_class_method :printable?

    def initialize(level: nil, deck: nil, text: nil, part: 1, layout: CopybookLayout.new)
      @level = level
      @deck = deck
      @text = text.to_s.strip.first(TEXT_LIMIT)
      @part = part.to_i
      @layout = layout
    end

    def entries
      @entries ||= readings.slice(*shown).map { |char, zhuyin| Entry.new(text: char, zhuyin:, strokes: strokes(char)) }
    end

    def missing = characters.reject { |char| drawable?(char) }

    def total = drawn.size

    def label
      return if @layout.regular?

      Calligraphy.label(@layout.script == "seal" ? Calligraphy.seal_label(shown) : "clerical_font")
    end

    def part = @part.clamp(1, parts.size.clamp(1, nil))

    def parts
      @parts ||= drawn.each_slice(per_part).with_index.map { |chars, index|
        first = (index * per_part) + 1
        first..(first + chars.size - 1)
      }
    end

    private

    def per_part = @layout.per_part

    def shown = drawn.each_slice(per_part).to_a.fetch(part - 1, [])

    def drawn
      @drawn ||= if @layout.ruler?
        []
      elsif @layout.sizes?
        characters.select { |char| drawable?(char) }.first(1)
      else
        characters.select { |char| drawable?(char) }
      end
    end

    def drawable?(char)
      return StrokeData.has?(char) if @layout.regular?

      standard.include?(char) && FONT_GAPS.fetch(@layout.script, []).exclude?(char)
    end

    def standard = @standard ||= STANDARD.value.to_set

    def strokes(char) = @layout.regular? ? JSON.parse(StrokeData.raw(char)).fetch("strokes") : []

    def characters = @characters ||= source.map(&:first).uniq

    def source
      @source ||= if @layout.ruler?
        []
      elsif @text.present? || @layout.sizes?
        typed(@text.presence || SAMPLE)
      elsif @deck
        collected
      else
        listed
      end
    end

    def typed(text)
      line = SentenceReadings.new.call([text])[text]
      aligned(text, SpokenTones.base(line&.zhuyin))
    end

    def collected
      @deck
        .lexemes
        .pluck(:text, :readings)
        .flat_map { |text, readings| aligned(text, first(readings.to_h["zhuyin"])) }
    end

    def listed = level_characters(@level).map { |char| [char, nil] }

    def level_characters(level)
      ContentCache.fetch("copybook", "level", level) { CharacterSheet.new(level:).characters }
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
      @taught ||= CharacterSheet
        .levels
        .sort_by { |level| level == @level ? 0 : level }
        .each_with_object({}) do |level, found|
          missing = shown - found.keys
          break found if missing.empty?

          inside = level_characters(level)
          chars = inside & missing
          found.merge!(CharacterSheet.new(level:).main_readings(chars, inside:)) if chars.any?
        end
    end

    def first(value) = value.to_s.split(ALTERNATIVES).first.to_s.strip
  end
end
