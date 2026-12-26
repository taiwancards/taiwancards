# frozen_string_literal: true

module Huayu
  class StarterTrack
    DATA = JsonData.new("huayu/starter_track.json", default: {}, watch: true)
    LOOKUP_KINDS = [*Lexeme::DICTIONARY_KINDS, :character].map(&:to_s).freeze
    REFRESH = 3
    SECONDS_PER_STEP = 16
    POOL = 12
    GLOSS_BREAK = %r{[;,/；，、／]}
    BRACKETED = /\s*[(（][^)）]*[)）]/

    extend LessonData

    Localized = LessonData::Localized

    Word = Data.define(:zh, :glosses) do
      include Localized

      def gloss(locale) = pick(glosses, locale)
    end

    Phrase = Data.define(:zh, :zhuyin, :translations) do
      include Localized

      def translation(locale) = pick(translations, locale)

      def spellings = [zh, zh.sub(/\P{Han}+\z/, "")].uniq
    end

    Lesson = Data.define(:slug, :number, :title, :promise, :symbols, :words, :capsule, :phrase) do
      include Localized

      def to_param = slug

      def title_for(locale) = pick(title, locale)

      def promise_for(locale) = pick(promise, locale)

      def capsule_for(locale) = pick(capsule, locale)

      def steps
        quizzed = symbols.any? ? symbols.size : REFRESH
        symbols.size + quizzed + (words.size * 2) + [capsule.presence, phrase].compact.size
      end

      def minutes = (steps * SECONDS_PER_STEP / 60.0).ceil
    end

    class << self
      def total = lessons.size

      def symbols_through(lesson) = lessons.take_while { |entry| entry.number <= lesson.number }.flat_map(&:symbols)

      def words_before(lesson) = lessons.take_while { |entry| entry.number < lesson.number }.flat_map(&:words)

      def words_after(lesson) = lessons.select { |entry| entry.number > lesson.number }.flat_map(&:words)

      def phrase_lexemes(phrase) = Lexeme.where(text: phrase.spellings).order(:kind, :id)

      def lexemes_for(words)
        Lexeme.where(kind: LOOKUP_KINDS).index_by_spelling(words.map(&:zh), preference: LOOKUP_KINDS)
      end

      def base_gloss(text) = text.to_s.gsub(BRACKETED, "").squish.downcase

      def meanings(gloss) = base_gloss(gloss).split(GLOSS_BREAK).map(&:strip).reject(&:empty?).to_set

      def choices(lesson, word, locale:, count:, random:)
        glosses = -> (words) { words.to_h { |entry| [entry.zh, entry.gloss(locale)] } }
        known = glosses.call(words_before(lesson).last(POOL) + lesson.words)
        others = distractors(word.zh, known, count: count - 1, random:, spare: glosses.call(words_after(lesson)))
        {word.zh => word.gloss(locale), **others}.to_a.shuffle(random:).to_h
      end

      def distractors(answer, glosses, count:, random:, spare: {})
        taken = meanings(glosses[answer])
        candidates = [glosses, spare].flat_map { |words| words.except(answer).to_a.shuffle(random:) }
        candidates.each_with_object({}) do |(key, gloss), picked|
          break picked if picked.size == count

          parts = meanings(gloss)
          next if parts.empty? || picked.key?(key) || taken.intersect?(parts)

          taken |= parts
          picked[key] = gloss
        end
      end

      private

      def build(raw)
        lessons = Array(raw["lessons"]).each_with_index.map { |row, index| build_lesson(row, index + 1) }.freeze
        {lessons:, by_slug: slug_index(lessons).freeze}.freeze
      end

      def build_lesson(row, number)
        phrase = row["phrase"].to_h
        Lesson.new(
          slug: row["slug"].to_s,
          number:,
          title: row["title"].to_h,
          promise: row["promise"].to_h,
          symbols: Array(row["symbols"]).freeze,
          words: Array(row["words"]).map { |word| Word.new(zh: word["zh"].to_s, glosses: word.except("zh")) }.freeze,
          capsule: row["capsule"].to_h,
          phrase: phrase_of(phrase)
        )
      end

      def phrase_of(row)
        return if row["zh"].blank?

        Phrase.new(zh: row["zh"], zhuyin: row["zhuyin"].to_s, translations: row.except("zh", "zhuyin"))
      end
    end
  end
end
