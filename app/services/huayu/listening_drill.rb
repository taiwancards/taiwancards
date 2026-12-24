# frozen_string_literal: true

module Huayu
  class ListeningDrill
    DATA = JsonData.new("huayu/listening_drill.json", default: {"tones" => {}, "sounds" => {}})
    ROUND = 20
    POOL = 60
    OPTIONS = 4
    ALL_TONES = "tones"
    TONE_PAIRS = {"t14" => [1, 4], "t23" => [2, 3], "t34" => [3, 4]}.freeze
    SOUNDS = %w[aspiration sibilants an_ang].freeze
    SETS = [ALL_TONES, *TONE_PAIRS.keys, *SOUNDS].freeze
    PLACES = {"t14" => [0]}.freeze
    LOCAL_PLACES = {"id" => {"t23" => [1]}}.freeze
    BOTH_PLACES = [0, 1].freeze
    FIRST = {
      "en" => %w[sibilants t34 t23 tones],
      "ru" => %w[aspiration tones],
      "vi" => %w[t14 t23 aspiration],
      "de" => %w[t23 aspiration],
      "id" => %w[t23 aspiration],
      "ja" => %w[aspiration an_ang]
    }.freeze
    UNSPOKEN = [3, 3].freeze
    TONE_MARKS = SpokenTones::BASE_MARKS
    FAMILIES = {"ㄐ" => "front", "ㄑ" => "front", "ㄒ" => "front", "ㄗ" => "flat", "ㄘ" => "flat", "ㄙ" => "flat"}.freeze

    class << self
      def order(locale = I18n.locale) = FIRST.fetch(locale.to_s, []) | SETS

      def contrasts(set)
        return DATA.value.dig("sounds", set).to_h.keys if SOUNDS.include?(set)

        spoken = DATA.value["tones"].keys.map { |pair| spoken_pair(pair) }.uniq
        tones = TONE_PAIRS[set]
        tones ? spoken.select { |pair| pair.split("-").map(&:to_i).intersect?(tones) } : spoken
      end

      def spoken_pair(pair) = pair == UNSPOKEN.join("-") ? "2-3" : pair
    end

    def initialize(set, locale: I18n.locale, rng: Random.new)
      @set = set
      @locale = locale
      @rng = rng
    end

    def items
      SOUNDS.include?(@set) ? sound_items : tone_items
    end

    private

    def tone_items
      picked = (@set == ALL_TONES ? one_of_each : contrasting).first(POOL)
      found = lexemes(picked)
      picked.lazy.filter_map { |text| found[text] && tone_item(found[text]) }.first(ROUND).shuffle(random: @rng)
    end

    def one_of_each
      buckets = DATA.value["tones"].values.map { |words| words.shuffle(random: @rng) }
      buckets.filter_map(&:first) + buckets.flat_map { |words| words.drop(1) }.shuffle(random: @rng)
    end

    def contrasting
      DATA
        .value["tones"]
        .select { |pair, _words| swaps(self.class.spoken_pair(pair).split("-").map(&:to_i)).any? }
        .values
        .flatten
        .shuffle(random: @rng)
    end

    def tone_item(lexeme)
      syllables = PronunciationTarget.new(lexeme).syllables
      spoken = syllables.pluck("tone")
      choices = tone_choices(spoken)
      return nil if choices.size < 2

      recorded(lexeme)&.merge(
        contrast: spoken.join("-"),
        answer: choices.index(spoken),
        options: choices.map { |tones| tone_option(tones, spoken, syllables.pluck("base_tone")) }
      )
    end

    def tone_choices(spoken)
      wrong = TONE_PAIRS.key?(@set) ? swaps(spoken).sample(1, random: @rng) : neighbors(spoken)
      TONE_PAIRS.key?(@set) ? [spoken, *wrong].sort : [spoken, *wrong].shuffle(random: @rng)
    end

    def swaps(spoken)
      tones = TONE_PAIRS.fetch(@set)
      places
        .select { |at| tones.include?(spoken[at]) }
        .map { |at| replaced(spoken, at, tones.without(spoken[at]).first) }
        .then { |found| found - [UNSPOKEN] }
    end

    def places = LOCAL_PLACES.dig(@locale.to_s, @set) || PLACES.fetch(@set, BOTH_PLACES)

    def neighbors(spoken)
      BOTH_PLACES
        .flat_map { |at| ToneQuiz::CONFUSABLE.fetch(spoken[at]).first(2).map { |tone| replaced(spoken, at, tone) } }
        .then { |found| found - [UNSPOKEN] }
        .sample(OPTIONS - 1, random: @rng)
    end

    def replaced(tones, at, tone) = tones.dup.tap { |out| out[at] = tone }

    def tone_option(tones, spoken, written)
      {
        main: tones.join(" + "),
        sub: tones.map { |tone| TONE_MARKS.fetch(tone) }.join(" "),
        why: (tone_reason(tones, spoken, written) if tones != spoken)
      }
    end

    def tone_reason(tones, spoken, written)
      at = BOTH_PLACES.find { |place| tones[place] != spoken[place] }
      return explain("third") if written[at] != spoken[at]

      explain("t#{[tones[at], spoken[at]].sort.join}")
    end

    def sound_items
      rows = DATA.value.dig("sounds", @set).to_h.flat_map { |contrast, pairs| pairs.map { |pair| [contrast, pair] } }
      found = lexemes(rows.flat_map(&:last))
      rows
        .shuffle(random: @rng)
        .lazy
        .filter_map { |contrast, pair| sound_item(contrast, pair.filter_map { |text| found[text] }) }
        .first(ROUND)
    end

    def sound_item(contrast, pair)
      return nil if pair.size < 2

      answer = @rng.rand(pair.size)
      recorded(pair[answer])&.merge(
        contrast:,
        answer:,
        options: pair.each_with_index.map { |lexeme, at|
          sound_option(lexeme, (sound_reason(contrast) if at != answer))
        }
      )
    end

    def sound_option(lexeme, why)
      {main: lexeme.text, sub: spoken_reading(lexeme).values_at("zhuyin", "pinyin").join(" · "), why:}
    end

    def sound_reason(contrast)
      return explain(@set) unless @set == "sibilants"

      explain(contrast.split("-").map { |initial| FAMILIES.fetch(initial, "curled") }.sort.join("_"))
    end

    def recorded(lexeme)
      clip = MoeAudio.for(lexeme.text, zhuyin: SpokenTones.first_variant(lexeme.readings["zhuyin"]))
      return nil if clip.nil?

      reading = spoken_reading(lexeme)
      {
        text: lexeme.text,
        zhuyin: reading["zhuyin"],
        pinyin: reading["pinyin"],
        meaning: GlossReadings.new(lexeme, locale: @locale).marked(lexeme.meaning(@locale)),
        clip: MoeAudio.clip_url(clip.scope, clip.id),
        stop_ms: clip.head_ms
      }
    end

    def spoken_reading(lexeme) = SpokenTones.plain(SpokenTones.call(lexeme.text, lexeme.readings))

    def lexemes(texts)
      Lexeme
        .unrestricted
        .where(kind: %i[character word], text: texts)
        .sort_by { |lexeme| lexeme.character? ? 1 : 0 }
        .index_by(&:text)
    end

    def explain(key) = I18n.t("listening_drill.why.#{key}", locale: @locale)
  end
end
