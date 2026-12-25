# frozen_string_literal: true

module Huayu
  class CharacterSheet
    DATA = JsonData.new("huayu/character_sheets.json")
    EVERYDAY = JsonData.new("huayu/taiwan_everyday.json", default: [])
    COLLOQUIAL = JsonData.new("huayu/frequency/colloquial.json", default: {})
    SCHOOL_LEVELS = JsonData.new("huayu/school_levels.json", default: [])
    SOURCES = [DATA, EVERYDAY, COLLOQUIAL, SCHOOL_LEVELS].freeze
    GRADE = /第(\d)/
    HAN = /\p{Han}/
    HAN_RUN = /\A\p{Han}+\z/
    ALTERNATIVES = " / "
    SHARE = 0.15
    FREQUENCY_TOP = 800
    EVIDENCE = 2
    NOVICE = %w[Novice1 Novice2].freeze
    PHRASE_LEVEL = 2
    NAMED_DOMAINS = %w[civics admin health transport housing].freeze
    FOREIGN_DOMAINS = %w[places travel slang].freeze
    UNFIT_DOMAINS = %w[slang civics faith].freeze
    LIFE_EXCLUDED_DOMAINS = %w[slang civics faith places travel].freeze
    VULGAR = "vulgar"
    NEUTRAL = "neutral"
    NEUTRAL_TONE = "˙"
    ACRONYMS = /\A(I|OK|TV|MRT|ATM)\b/
    NAMED = /\A(the )?\p{Lu}/
    TAIWAN = "臺"
    NAMED_LEVEL = 3
    WORD_LENGTH = 2..4
    WORDS = 3
    MORE_WORDS = 2
    OWN_WORD_LEVEL = 4
    COLLOQUIAL_TOP = 5000
    COLLOQUIAL_OFFSET = 20_000
    EXAMPLE_LEVEL = 5
    EXAMPLE_FREQUENCY = 1..20_000
    UNRANKED = 99_999
    UNGRADED = 9
    SENTENCE_LENGTH = 4..14
    SENTENCE_LEVEL = 2
    SENTENCE_CENTER = 9
    TAI_FOR_TAIWAN = /台(灣|北|中|南|東|幣|大|鐵)/
    LATIN_OR_DIGIT = /[A-Za-z0-9０-９]/
    FULL_STOP = /[。？！?!]\z/
    CHINA_CONTEXT = /中國|大陸|內地|北京|上海|廣州|深圳|人民幣|共產黨|解放軍/
    GLOSS_BREAK = /\s*[;；]\s*/
    GLOSS_PARTS = 2
    READING_MARK = /\A[(（]([^)）]+)[)）]/
    PART_BREAK = /[;；,，]/
    CANGJIE = %w[
      日
      月
      金
      木
      水
      火
      土
      竹
      戈
      十
      大
      中
      一
      弓
      人
      心
      手
      口
      尸
      廿
      山
      女
      田
      難
      卜
      重
    ]
      .freeze

    Word = Data.define(:text, :zhuyin, :pinyin, :meaning) do
      def syllables = SyllablePairs.call(zhuyin, pinyin)
    end

    Reading = Data.define(:zhuyin, :pinyin, :meaning, :words, :note)
    Note = Data.define(:label, :target, :definition)
    Sentence = Data.define(:text, :meaning)
    Bridge = Data.define(:form, :note)
    Row = Data.define(
      :position,
      :text,
      :source,
      :frequency,
      :readings,
      :radical,
      :kind,
      :semantic,
      :semantic_meaning,
      :phonetic,
      :phonetic_zhuyin,
      :cangjie_parts,
      :sentence,
      :bridge
    ) do
      def main = readings.first

      def more = readings.drop(1)
    end

    Candidate = Data.define(:id, :text, :zhuyin, :english, :chengyu, :tbcl_grade, :freq_rank)
    CANDIDATE_COLUMNS = [
      "parent.id",
      "parent.text",
      "parent.readings ->> 'zhuyin'",
      "parent.meanings ->> 'en'",
      "COALESCE(parent.data ->> 'chengyu', 'false') <> 'false'",
      "parent.tbcl_grade",
      "parent.freq_rank"
    ]
      .map { |column| Arel.sql(column) }
      .freeze

    class << self
      def levels = DATA.value.fetch("levels", {}).keys.map(&:to_i).sort

      def level?(level) = levels.include?(level.to_i)

      def version
        values = SOURCES.map(&:value)
        return @version if @versioned&.zip(values)&.all? { |before, now| before.equal?(now) }

        @versioned = values
        @version = Digest::SHA256.hexdigest(values.map { |value| JSON.generate(value) }.join("\n"))[0, 12]
      end

      def bridge(char, locale = I18n.locale)
        entry = DATA.value.dig("bridges", char.to_s, Locales.key(locale))
        entry && Bridge.new(form: entry["form"], note: entry["note"])
      end
    end

    def initialize(level:, locale: I18n.locale, list: nil)
      @level = level.to_i
      @locale = locale
      @key = Locales.key(locale)
      @list = list
    end

    def characters
      @characters ||= begin
        ranked = core + additions
        lexemes = character_lexemes(ranked)
        ranked.select { |char| lexemes.key?(char) }.sort_by { |char| [lexemes[char].freq_rank || UNRANKED, char] }
      end
    end

    def core
      @core ||= level_texts.flat_map { |text| text.scan(HAN) }.uniq - earlier.to_a
    end

    def additions
      @additions ||= begin
        excluded = settings.fetch("excluded", [])
        counts = Hash.new { |hash, key| hash[key] = Set.new }
        evidence_words.each { |word|
          word.scan(HAN).uniq.each { |char| counts[char] << word unless core.include?(char) || earlier.include?(char) }
        }
        lexemes = character_lexemes(counts.keys)
        pool = counts
          .select { |char, words| words.size >= EVIDENCE && lexemes[char]&.freq_rank.to_i.between?(1, FREQUENCY_TOP) }
          .keys
          .reject { |char| excluded.include?(char) }
          .sort_by { |char| [lexemes[char].freq_rank, char] }
        pool.first((core.size * SHARE).floor)
      end
    end

    def rows
      chars = characters
      lexemes = character_lexemes(chars)
      groups = with_lexemes(level_groups)
      sentences = chosen_sentences(chars, lexemes, groups)
      components = component_lexemes(lexemes.values)
      chars.each_with_index.map do |char, index|
        row(index + 1, lexemes[char], groups[char], sentences[char], components)
      end
    end

    def level_groups
      return picked_groups(characters, character_lexemes(characters)) if @list

      ContentCache.fetch("character_sheet", self.class.version, "groups", @level) {
        picked_groups(characters, character_lexemes(characters))
      }
    end

    def main_readings(chars, inside: characters)
      picked_groups(chars, character_lexemes(chars), inside:).transform_values { |groups| groups.dig(0, 0, "zhuyin") }
    end

    def sentence_candidates(limit)
      chars = characters
      lexemes = character_lexemes(chars)
      sentence_pools(chars, lexemes, reading_groups(chars, lexemes)).transform_values { |pool| pool.first(limit) }
    end

    private

    def settings = DATA.value.dig("levels", @level.to_s) || {}

    def earlier
      @earlier ||= (1...@level)
        .flat_map { |level|
          self.class.new(level:, locale: @locale, list: @list).characters
        }
        .to_set
    end

    def sentence_level = [@level, SENTENCE_LEVEL].max

    def level_texts
      @level_set ||= listed.filter_map { |row, grade| row["traditional"] if grade == @level }.to_set
    end

    def listed
      @listed ||= (@list || SCHOOL_LEVELS.value)
        .reject { |row| row["variant_of"] || row["appendix"] }
        .filter_map { |row| (grade = row["level"].to_s[GRADE, 1]) && [row, grade.to_i] }
    end

    def listed_readings
      @listed_readings ||= listed
        .select { |row, grade|
          row["source"] == "word" && row["traditional"].to_s.length == 1 && grade <= reading_level
        }
        .group_by { |row, _| row["traditional"] }
        .transform_values { |rows|
          rows.select { |_, grade| grade == rows.map(&:last).min }.map { |row, _| row["pinyin"] }
        }
    end

    def reading_level = [@level + 2, OWN_WORD_LEVEL].max

    def own_reading(lexeme, readings, headline)
      leading = DATA.value.dig("leading_readings", lexeme.text)
      return readings.find { |reading| reading["zhuyin"] == leading } if leading

      listed = Array(listed_readings[lexeme.text])
      return headline if listed.include?(headline["pinyin"])

      readings.find { |reading| listed.include?(reading["pinyin"]) } ||
        (headline if level_texts.include?(lexeme.text) || own_words.include?(lexeme.text))
    end

    def character_lexemes(chars)
      @character_lexemes ||= {}
      missing = chars - @character_lexemes.keys
      if missing.any?
        found = Lexeme.where(kind: :character, text: missing).index_by(&:text)
        missing.each { |char| @character_lexemes[char] = found[char] }
      end

      @character_lexemes.slice(*chars).compact
    end

    def evidence_words
      (novice_words + phrase_words + sign_words + everyday_words + notice_words).uniq
    end

    def novice_words
      @novice_words ||= Lexeme
        .where(kind: %i[word character])
        .where("lexemes.data ->> 'tocfl_level' IN (?)", NOVICE)
        .distinct
        .pluck(:text)
    end

    def phrase_words
      TaiwanPhrases.patterns(level: PHRASE_LEVEL).map { |pattern| pattern.text.gsub(TaiwanPhrases::SLOT, "") }.uniq
    end

    def sign_words
      @sign_words ||= begin
        signs = DATA.value.fetch("signs", [])
        Lexeme
          .where(kind: :word, restricted: false, text: signs)
          .or(Lexeme.where(kind: :character, text: signs))
          .distinct
          .pluck(:text)
      end
    end

    def everyday_words
      everyday_rows
        .select { |text, data, english| everyday_word?(data, english) }
        .map(&:first)
    end

    def everyday_word?(data, english)
      data["tier"].to_i == 1 &&
        data["lat"].nil? &&
        data["register"] == NEUTRAL &&
        !FOREIGN_DOMAINS.include?(data["domain"]) &&
        !intimate_or_rude?(data) &&
        (!english.to_s.match?(NAMED) || NAMED_DOMAINS.include?(data["domain"]))
    end

    def everyday_rows
      @everyday_rows ||= EVERYDAY.value.map { |row| [row["text"], row, row["en"]] }
    end

    def notice_words
      titles = TaiwanNotices.all.map(&:zh).compact
      Lexeme.where(kind: :word, restricted: false, text: titles).distinct.pluck(:text)
    end

    def life_words(tiers)
      everyday = everyday_rows.select do |_, data, _|
        tiers.cover?(data["tier"].to_i) &&
          data["lat"].nil? &&
          !intimate_or_rude?(data) &&
          !LIFE_EXCLUDED_DOMAINS.include?(data["domain"])
      end

      (novice_words + sign_words + everyday.map(&:first)).to_set
    end

    def life_first = @life_first ||= life_words(1..1)

    def life_examples = @life_examples ||= life_words(1..2)

    def unfit_words
      @unfit_words ||= everyday_rows
        .select { |_, data, _| unfit?(data) }
        .to_set(&:first)
    end

    def unfit?(data)
      UNFIT_DOMAINS.include?(data["domain"]) || (intimate_or_rude?(data) && data["homonym"] != true)
    end

    def intimate_or_rude?(data)
      data["register"] == VULGAR || data["insult"] == true || data["domain"] == Lexeme::INTIMATE_TOPIC
    end

    def excluded_words = @excluded_words ||= DATA.value.fetch("excluded_words", []).to_set

    def marker_words = @marker_words ||= ChinaMarker.active.pluck(:word).to_set

    def reading_groups(chars, lexemes) = with_lexemes(picked_groups(chars, lexemes))

    def picked_groups(chars, lexemes, inside: chars)
      @inside = inside.to_set
      candidates = candidate_words(lexemes.values.map(&:id))
      chars.to_h do |char|
        lexeme = lexemes[char]
        pool = Array(candidates[lexeme.id]).select { |word| fit_word?(word) && syllable(word, char) }
        groups = groups_for(char, lexeme, pool.sort_by { |word| example_order(word) })
        [char, groups.map { |reading, *lists| [reading, *lists.map { |words| ids_of(words) }] }]
      end
    end

    def ids_of(words) = words.map { |word| word.is_a?(Candidate) ? word.id : word }

    def candidate_words(ids)
      words = {}
      LexemeLink
        .where(child_id: ids)
        .joins(:parent)
        .where(parent: {kind: Lexeme.kinds[:word], restricted: false})
        .where("char_length(parent.text) BETWEEN ? AND ?", WORD_LENGTH.min, WORD_LENGTH.max)
        .pluck(:child_id, *CANDIDATE_COLUMNS)
        .group_by(&:first)
        .transform_values { |rows|
          rows.map { |_, id, *fields| words[id] ||= Candidate.new(id, *fields) }.uniq(&:id)
        }
    end

    def with_lexemes(groups)
      found = Lexeme.where(id: groups.values.flatten.grep(Integer).uniq).index_by(&:id)
      groups.transform_values do |rows|
        rows.map do |reading, *lists|
          [reading, *lists.map { |words| words.filter_map { |word| word.is_a?(Integer) ? found[word] : word } }]
        end
      end
    end

    def groups_for(char, lexeme, pool)
      headline = reading_of(lexeme.readings)
      listed = DATA.value.dig("readings", char)
      every = listed ? listed.map { |reading| reading_of(reading) } : dictionary_readings(lexeme, headline)
      if SpokenTones::CITATION.key?(char)
        citation = every.find { |reading| reading == headline } || headline
        return [[citation, pool.select { |word| usable?(word) }.first(WORDS)]]
      end

      own = own_reading(lexeme, every, headline)
      readings = listed ? every : merged(every, own)
      grouped = readings.to_h { |reading| [reading, []] }
      exact, loose = pool.partition { |word|
        readings.any? { |candidate| syllable(word, char) == candidate["zhuyin"] }
      }
      exact.each { |word| grouped[readings.find { |candidate| syllable(word, char) == candidate["zhuyin"] }] << word }
      loose.each do |word|
        matching = readings.select { |candidate| same_reading?(word, char, candidate) }
        reading = matching.find { |candidate| candidate == own } ||
          matching.max_by { |candidate| grouped[candidate].size }
        grouped[reading] << word if reading
      end

      ordered = grouped.keys.sort_by.with_index do |reading, index|
        words = grouped[reading]
        [
          reading == own ? 0 : 1,
          words.any? { |word| eligible?(word) } ? 0 : 1,
          words.first ? example_order(words.first) : [],
          index
        ]
      end

      chosen = DATA.value.dig("example_words", char)
      ordered.each_with_index.filter_map do |reading, index|
        words = grouped[reading]
        next if listed.nil? && index.positive? && words.none? { |word| eligible?(word) }

        limit = index.zero? ? WORDS : MORE_WORDS
        next [reading, chosen_words(chosen, words, listed, reading).first(limit), []] if chosen

        shown = words.select { |word| usable?(word) || eligible?(word) }
        shown = ministry_words(listed, reading) if shown.empty?
        [reading, shown.first(limit), words.first(limit)]
      end
    end

    def chosen_words(chosen, words, listed, reading)
      pool = words.index_by(&:text).reverse_merge(ministry_words(listed, reading).index_by { |word| word["text"] })
      pool.values_at(*chosen).compact
    end

    def dictionary_readings(lexeme, headline)
      [headline, *Array(lexeme.data["readings"]).map { |reading| reading_of(reading) }]
        .reject { |reading| reading["zhuyin"].blank? }
        .uniq
    end

    def ministry_words(listed, reading)
      Array(listed).find { |row| reading_of(row) == reading }.to_h.fetch("words", []).reject { |word|
        excluded_words.include?(word["text"])
      }
    end

    def merged(readings, own)
      toned = readings.reject { |reading| neutral?(reading["zhuyin"]) }
      readings.reject { |reading|
        reading != own && neutral?(reading["zhuyin"]) && toned.any? { |other| plain(other) == plain(reading) }
      }
    end

    def neutral?(zhuyin) = zhuyin.to_s.start_with?(NEUTRAL_TONE)

    def plain(reading) = ReadingForms.plain_zhuyin(reading["zhuyin"])

    def fit_word?(word)
      text = word.text
      return false if ChinaGuard.marker?(text) || marker_words.include?(text) || unfit_words.include?(text)
      return false if word.chengyu || excluded_words.include?(text) || text.match?(TAI_FOR_TAIWAN)

      !(named?(word) && !text.include?(TAIWAN) && grade(word) > NAMED_LEVEL)
    end

    def usable?(word)
      grade(word) <= EXAMPLE_LEVEL ||
        life_examples.include?(word.text) ||
        colloquial?(word) ||
        (word.tbcl_grade.nil? && EXAMPLE_FREQUENCY.cover?(word.freq_rank.to_i))
    end

    def eligible?(word)
      grade(word) <= reading_level || colloquial?(word) || life_evidence.include?(word.text)
    end

    def life_evidence = @life_evidence ||= (novice_words + sign_words + everyday_words + notice_words).to_set

    def colloquial?(word) = colloquial_rank(word.text).to_i.between?(1, COLLOQUIAL_TOP)

    def colloquial_rank(text)
      @colloquial_ranks ||= COLLOQUIAL
        .value
        .fetch("words", {})
        .sort_by { |_, count| -count }
        .each_with_index
        .to_h { |(word, _), index| [word, index + 1] }
      @colloquial_ranks[text]
    end

    def own_words
      @own_words ||= listed
        .select { |row, grade| row["source"] == "word" && grade <= reading_level }
        .to_set { |row, _| row["traditional"] }
    end

    def syllable(word, char)
      syllables = (DATA.value.dig("word_readings", word.text, "zhuyin") || first(word.zhuyin)).split
      syllables[word.text.index(char)] if syllables.size == word.text.length
    end

    def same_reading?(word, char, reading)
      own = syllable(word, char)
      shown = reading["zhuyin"]
      own == shown || (neutral?(own) && ReadingForms.plain_zhuyin(own) == ReadingForms.plain_zhuyin(shown))
    end

    def reading_of(value) = {"zhuyin" => first(value.to_h["zhuyin"]), "pinyin" => first(value.to_h["pinyin"])}

    def named?(word)
      english = word.english.to_s
      english.match?(NAMED) && !english.match?(ACRONYMS)
    end

    def grade(word) = word.tbcl_grade || UNGRADED

    def example_order(word)
      level = word.tbcl_grade
      bucket = if level && level <= @level
        0
      else
        life_first.include?(word.text) ? 1 : 2
      end

      outside = word.text.scan(HAN).any? { |char| !@inside.include?(char) } ? 1 : 0
      rank = word.freq_rank || colloquial_rank(word.text)&.+(COLLOQUIAL_OFFSET) || UNRANKED
      [bucket, outside, level || UNGRADED, rank, word.text]
    end

    def chosen_sentences(chars, lexemes, words)
      choices = DATA.value.fetch("sentences", {})
      chosen = Lexeme.where(kind: :sentence, text: choices.values.compact).index_by(&:text)
      automatic = sentence_pools(chars.reject { |char| choices.key?(char) }, lexemes, words)
      chars.to_h do |char|
        [char, choices.key?(char) ? chosen[choices[char]] : automatic[char]&.first]
      end
    end

    def sentence_pools(chars, lexemes, words)
      return {} if chars.empty?

      inside = characters.to_set
      own = Lexeme.where(kind: :word, text: chars).group_by(&:text)
      targets = chars.to_h { |char|
        [char, [lexemes[char], *own[char], *words[char].flat_map { |group| group[1] }.grep(Lexeme)].map(&:id)]
      }
      rejected = SentenceRejectStore.texts
      candidates = Lexeme
        .where(kind: :sentence)
        .visible_to(nil)
        .joins("JOIN sentence_words ON sentence_words.sentence_id = lexemes.id")
        .joins(:sentence_profile)
        .where(sentence_words: {lexeme_id: targets.values.flatten.uniq})
        .where(sentence_profiles: {tbcl_index: ..sentence_level, han_length: SENTENCE_LENGTH})
        .where("coalesce(btrim(lexemes.meanings ->> ?), '') <> ''", @key)
        .select("lexemes.*", "sentence_words.lexeme_id AS target_id")
        .order(:id)
        .to_a
        .select { |sentence| fit_sentence?(sentence, rejected) }
        .group_by(&:target_id)
      chars.to_h do |char|
        pool = targets[char].flat_map { |id| Array(candidates[id]) }.uniq(&:id).select { |sentence|
          sentence.text.include?(char)
        }
        [char, pool.sort_by { |sentence| sentence_order(sentence, inside) }]
      end
    end

    def fit_sentence?(sentence, rejected)
      text = sentence.text
      !rejected.include?(text) &&
        sentence.data["taiwan"] != false &&
        SENTENCE_LENGTH.cover?(text.scan(HAN).size) &&
        !ChinaGuard.marker?(text) &&
        !text.match?(TAI_FOR_TAIWAN) &&
        !text.match?(LATIN_OR_DIGIT) &&
        !text.match?(CHINA_CONTEXT) &&
        text.match?(FULL_STOP)
    end

    def sentence_order(sentence, inside)
      han = sentence.text.scan(HAN)
      [
        han.count { |char| !inside.include?(char) },
        sentence.data.key?("audio") ? 0 : 1,
        (han.size - SENTENCE_CENTER).abs / 3,
        sentence.id
      ]
    end

    def component_lexemes(lexemes)
      parts = lexemes
        .flat_map { |lexeme| lexeme.data.fetch("etymology", {}).values_at("semantic", "phonetic") }
        .compact
        .uniq
      Lexeme.where(kind: %i[character radical], text: parts).order(:kind).each_with_object({}) do |part, found|
        found[part.text] ||= part
      end
    end

    def row(position, lexeme, groups, sentence, components)
      char = lexeme.text
      etymology = lexeme.data.fetch("etymology", {})
      semantic = etymology["semantic"].presence
      phonetic = etymology["phonetic"].presence if useful_phonetics.include?(char)
      Row.new(
        position:,
        text: char,
        source: core.include?(char) ? :tbcl : :life,
        frequency: lexeme.freq_rank,
        readings: shown_readings(lexeme, groups, sentence),
        radical: lexeme.data["radical"],
        kind: etymology["type"].presence,
        semantic:,
        semantic_meaning: semantic && component_meaning(char, semantic, components[semantic]),
        phonetic:,
        phonetic_zhuyin: phonetic && full_tone(components[phonetic]),
        cangjie_parts: lexeme.data["cangjie"].to_s.downcase.chars.filter_map { |letter|
          (part = CANGJIE[letter.ord - 97]) && [part, letter.upcase]
        },
        sentence: sentence && Sentence.new(text: sentence.text, meaning: sentence.meanings[@key].presence),
        bridge: bridge_for(char)
      )
    end

    def component_meaning(char, component, lexeme)
      role = DATA.value.dig("component_roles", char) || component
      DATA.value.dig("component_meanings", role, @key) ||
        lexeme&.meanings&.dig(@key).to_s.split(PART_BREAK).first&.strip.presence
    end

    def bridge_for(char) = self.class.bridge(char, @locale)

    def shown_readings(lexeme, groups, sentence)
      groups.each_with_index.map do |(reading, words, rest), index|
        examples = words.map { |word| example(word) }
        examples = [fragment(lexeme.text, sentence)].compact if index.zero? && examples.empty?
        examples = Array(rest).map { |word| example(word) } if examples.empty?
        Reading.new(
          zhuyin: reading["zhuyin"],
          pinyin: reading["pinyin"],
          meaning: short(meaning_for(lexeme, reading, index.zero?)),
          words: examples,
          note: (note_for(lexeme.text, reading) if examples.empty?)
        )
      end
    end

    def note_for(char, reading)
      note = DATA.value.dig("reading_notes", char, reading["zhuyin"])
      return if note.nil?

      label, target = note["label"].split(":", 2)
      Note.new(label:, target:, definition: note["definition"])
    end

    def meaning_for(lexeme, reading, main)
      curated = DATA.value.dig("reading_meanings", lexeme.text, reading["zhuyin"], @key)
      return curated if curated
      return lexeme.meanings[@key] if main

      lexeme.senses.find_by(reading: reading["pinyin"])&.meanings&.dig(@key).presence || lexeme.meanings[@key]
    end

    def fragment(char, sentence)
      return if sentence.nil?

      text = DATA.value.dig("fragments", char)
      text = segment_around(char, sentence.text) unless text && sentence.text.include?(text)
      return if text.nil? || text.scan(HAN).size < 2 || !sentence.text.include?(text)

      line = SentenceReadings.new(analyzer:).call([text])[text]
      line &&
        Word.new(
          text:,
          zhuyin: line.zhuyin,
          pinyin: line.pinyin,
          meaning: DATA.value.dig("fragment_meanings", char, @key)
        )
    end

    def segment_around(char, text)
      tokens = analyzer.segment(text)
      at = tokens.index { |token| token.include?(char) }
      return if at.nil?

      after = tokens[at + 1]
      before = tokens[at - 1] if at.positive?
      if after&.match?(HAN_RUN)
        tokens[at] + after
      elsif before&.match?(HAN_RUN)
        before + tokens[at]
      else
        tokens[at]
      end
    end

    def analyzer = @analyzer ||= TextAnalyzer.new

    def example(word)
      return ministry_example(word) if word.is_a?(Hash)

      reading = DATA.value.dig("word_readings", word.text) || reading_of(word.readings)
      spoken = SpokenTones.call(word.text, reading)
      Word.new(
        text: word.text,
        zhuyin: spoken["zhuyin"],
        pinyin: spoken["pinyin"],
        meaning: word_meaning(word.text) || short_for(word.text, reading["zhuyin"], word.meanings[@key])
      )
    end

    def ministry_example(word)
      printed = word.slice("zhuyin", "pinyin")
      reading = DATA.value.dig("word_readings", word["text"]) || printed
      spoken = SpokenTones.call(word["text"], reading)
      sounds = [printed, reading].map { |row| ReadingForms.plain_zhuyin(row["zhuyin"]) }
      known = Lexeme
        .where(kind: %i[word collocation], text: word["text"], restricted: false)
        .order(:kind)
        .find { |lexeme|
          sounds.include?(ReadingForms.plain_zhuyin(first(lexeme.readings["zhuyin"])))
        }
      Word.new(
        text: word["text"],
        zhuyin: spoken["zhuyin"],
        pinyin: spoken["pinyin"],
        meaning: word_meaning(word["text"]) ||
          short_for(word["text"], reading["zhuyin"], word.dig("meanings", @key) || known&.meanings&.dig(@key))
      )
    end

    def word_meaning(text) = DATA.value.dig("word_meanings", text, @key).presence

    def useful_phonetics = @useful_phonetics ||= DATA.value.fetch("useful_phonetics", []).to_set

    def first(value) = value.to_s.split(ALTERNATIVES).first.to_s.strip

    def full_tone(component)
      own = first(component&.readings&.dig("zhuyin")).presence
      return own unless own&.start_with?(ReadingQuery::NEUTRAL)

      component.reading_set.map { |reading| first(reading["zhuyin"]) }.find { |reading|
        !reading.start_with?(ReadingQuery::NEUTRAL)
      } ||
        own
    end

    def short(value) = joined(gloss_parts(value))

    def short_for(text, zhuyin, value)
      joined(gloss_parts(value).reject { |part| other_reading?(text, zhuyin, part) })
    end

    def gloss_parts(value) = (value.is_a?(Array) ? value.join("; ") : value.to_s).split(GLOSS_BREAK)

    def joined(parts) = parts.first(GLOSS_PARTS).join(Locales.writes_han?(@locale) ? "；" : "; ").presence

    def other_reading?(text, zhuyin, part)
      marked = Zhuyin.from_pinyin(part[READING_MARK, 1]).to_s.split
      return false if marked.empty? || marked == zhuyin.to_s.split

      chars = text.scan(HAN)
      chars.size == marked.size && chars.zip(marked).all? { |char, syllable| known_reading?(char, syllable) }
    end

    def known_reading?(char, syllable)
      @known_readings ||= {}
      @known_readings[char] ||= Lexeme
        .where(kind: :character, text: char)
        .flat_map { |lexeme| lexeme.reading_set.flat_map { |reading| reading["zhuyin"].to_s.split(ALTERNATIVES) } }
      @known_readings[char].include?(syllable)
    end
  end
end
