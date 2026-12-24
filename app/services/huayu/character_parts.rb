# frozen_string_literal: true

module Huayu
  class CharacterParts
    DATA = JsonData.new(
      "huayu/character_parts.json",
      default: {
        "radical" => {},
        "build" => {},
        "families" => [],
        "too_close" => [],
        "other_reading_senses" => {},
        "look_alike" => []
      }
    )
    MODES = %w[radical build family].freeze
    LEVELS = 1..5
    ROUND = {"radical" => 10, "build" => 10, "family" => 5}.freeze
    SPARE = 2
    OPTIONS = 4
    REAL_OPTIONS = 2
    TILES = 6
    FAMILY_MIN = 3
    FAMILY_DECOYS = 4
    FAMILY_TILES = 8
    FAMILY_MAX_TILES = 10
    BLANK = "□"
    LETTER = /[\p{L}&&[^#{BLANK}]]/
    PHONETIC_COMPOUND = "pictophonetic"
    AMBIGUOUS_PART = "阝"

    class << self
      def built = @built ||= DATA.value["build"].to_h { |text, parts| [parts.join, text] }

      def look_alike?(one, other)
        one == other || DATA.value["look_alike"].any? { |group| group.include?(one) && group.include?(other) }
      end

      def too_close?(one, other)
        DATA.value["too_close"].any? { |group| group.include?(one) && group.include?(other) }
      end
    end

    def initialize(mode, locale: I18n.locale, rng: Random.new)
      @mode = mode
      @locale = locale
      @rng = rng
    end

    def levels
      return LEVELS.select { |level| families(level).any? } if @mode == "family"

      graded.values.uniq.sort
    end

    def items(level)
      send(:"#{@mode}_items", level)
    end

    private

    def table = DATA.value[@mode]

    def radical_items(level)
      asked = candidates(level)
      load(asked.flat_map { |text| [text, *table[text]["real"].values] })
      asked.lazy.filter_map { |text| radical_item(text, table[text]) }.first(ROUND["radical"])
    end

    def radical_item(text, entry)
      asked = question(text)
      return nil if asked.nil?

      asked.merge(
        part: entry["part"],
        strokes: entry["strokes"],
        why: why(text, entry["part"]),
        options: [{part: entry["part"], right: true}, *wrong_options(entry)].shuffle(random: @rng)
      )
    end

    def wrong_options(entry)
      real = entry["real"].select { |_part, text| @loaded.key?(text) }.keys.shuffle(random: @rng)
      none = entry["none"].shuffle(random: @rng)
      picked = (real.first(REAL_OPTIONS) + none + real.drop(REAL_OPTIONS)).first(OPTIONS - 1)
      picked.map { |part|
        made = entry["real"][part]
        {part:, made: made && card(made), note: explain(made ? "made" : "none", part:)}
      }
    end

    def build_items(level)
      parts = at_level(level).flat_map { |text| table[text].drop(1) }.uniq
      picked = candidates(level).map { |text| [text, build_tiles(text, parts)] }
      load(picked.flat_map { |text, tiles| [text, *made_from(text, tiles).values] })
      picked.lazy.filter_map { |text, tiles| build_item(text, tiles) }.first(ROUND["build"])
    end

    def build_item(text, tiles)
      asked = question(text)
      asked&.merge(
        parts: table[text].drop(1),
        column: table[text].first == "⿱",
        tiles:,
        made: made_from(text, tiles).select { |_pair, made| @loaded.key?(made) }.transform_values { |made| card(made) }
      )
    end

    def build_tiles(text, parts)
      own = table[text].drop(1)
      tiles = own.dup
      (swaps(text).shuffle(random: @rng).first(REAL_OPTIONS) + parts.shuffle(random: @rng)).each do |part|
        break if tiles.size == TILES
        next if tiles.any? { |tile| self.class.look_alike?(tile, part) }
        next if made_from(text, [*own, part]).values.any? { |made| self.class.too_close?(text, made) }

        tiles << part
      end

      tiles.shuffle(random: @rng)
    end

    def swaps(text)
      form, first, last = table[text]
      @partners ||= table.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |(_, (shape, one, two)), found|
        found[[shape, 0, one]] << two
        found[[shape, 1, two]] << one
      end

      @partners[[form, 0, first]] + @partners[[form, 1, last]] - [first, last]
    end

    def made_from(text, tiles)
      tiles
        .permutation(2)
        .filter_map { |pair| (made = self.class.built["#{table[text].first}#{pair.join}"]) && [pair.join, made] }
        .to_h
        .reject { |_pair, made| made == text }
    end

    def family_items(level)
      picked = families(level).shuffle(random: @rng).first(ROUND["family"])
      load(picked.flat_map { |row| row["members"].values })
      picked.map { |row| family_item(row) }
    end

    def family_item(row)
      members = row["members"].map { |part, text| {part:, made: card(text)} }
      wanted = [FAMILY_DECOYS, FAMILY_TILES - members.size].max
      decoys = row["none"].sample(wanted, random: @rng).map { |part| {part:, note: explain("none", part:)} }
      {
        part: row["part"],
        hint: explain("family_hint", part: row["part"]),
        total: members.size,
        tiles: (members + decoys).shuffle(random: @rng)
      }
    end

    def families(level)
      DATA.value["families"].filter_map do |row|
        members = row["members"].select { |_part, text| graded[text]&.<=(level) }
        row.merge("members" => members) if members.size >= FAMILY_MIN
      end
    end

    def candidates(level) = at_level(level).sample(ROUND[@mode] * SPARE, random: @rng)

    def at_level(level) = graded.select { |_text, grade| grade == level }.keys

    def graded
      @graded ||= Lexeme
        .unrestricted
        .where(kind: :character, text: known_texts, level_index: LEVELS)
        .pluck(:text, :level_index)
        .to_h
    end

    def known_texts
      @mode == "family" ? DATA.value["families"].flat_map { |row| row["members"].values } : table.keys
    end

    def load(texts)
      @loaded = Lexeme.unrestricted.where(kind: :character, text: texts.uniq).index_by(&:text)
      @radicals = Lexeme.where(kind: :radical).index_by(&:text)
    end

    def question(text)
      cue = cue(text)
      cue && card(text).merge(cue: marked(@loaded.fetch(text), cue))
    end

    def card(text)
      lexeme = @loaded.fetch(text)
      reading = SpokenTones.plain(SpokenTones.call(text, lexeme.readings))
      {text:, zhuyin: reading["zhuyin"], pinyin: reading["pinyin"], meaning: marked(lexeme, meaning(lexeme))}
    end

    def meaning(lexeme)
      GlossReadings.new(lexeme, locale: @locale).of_main_reading(
        lexeme.meaning(@locale),
        except: DATA.value["other_reading_senses"].to_h.fetch(lexeme.text, [])
      )
    end

    def marked(lexeme, gloss) = GlossReadings.new(lexeme, locale: @locale).marked(gloss)

    def cue(text)
      gloss = meaning(@loaded.fetch(text))
      senses = gloss.split(GlossReadings::BREAK)
      open = senses.reject { |sense| sense.include?(text) }.presence || senses
      hidden = open.join(gloss[GlossReadings::BREAK]).gsub(text, BLANK)
      hidden if hidden.match?(LETTER)
    end

    def why(text, part)
      key = carries_meaning?(@loaded.fetch(text)) ? "why_meaning" : "why_listed"
      explain(key, char: text, part:, meaning: part_meaning(text, part))
    end

    def carries_meaning?(lexeme)
      etymology = lexeme.data.fetch("etymology", {})
      etymology["type"] == PHONETIC_COMPOUND && radical_of(etymology["semantic"]) == radical_of(lexeme.data["radical"])
    end

    def radical_of(part) = RadicalImporter::VARIANTS.fetch(part, part)

    def part_meaning(text, part)
      canonical = @loaded.fetch(text).data["radical_canonical"]
      meanings = CharacterSheet::DATA.value.fetch("component_meanings", {})
      key = Locales.key(@locale)
      (meanings.dig(part, key) unless part == AMBIGUOUS_PART) ||
        meanings.dig(canonical, key) ||
        @radicals[canonical]&.meaning(@locale)
    end

    def explain(key, **) = I18n.t("character_parts.#{key}", locale: @locale, **)
  end
end
