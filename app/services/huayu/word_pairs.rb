# frozen_string_literal: true

module Huayu
  class WordPairs
    extend LessonData

    DATA = JsonData.new("huayu/word_pairs.json", default: {"pairs" => []}, watch: true)
    LEVELS = %w[A1 A2 B1 B2].freeze

    Word = Data.define(:zh, :pinyin, :zhuyin, :glosses) do
      include LessonData::Localized

      def gloss(locale) = pick(glosses, locale)
    end

    Example = Data.define(:zh, :translations) do
      include LessonData::Localized

      def translation(locale) = Locales.sentence(translations, locale)
    end

    Use = Data.define(:word, :notes, :examples) do
      include LessonData::Localized

      def note(locale) = pick(notes, locale)
    end

    Mistake = Data.define(:wrong, :right, :notes) do
      include LessonData::Localized

      def note(locale) = pick(notes, locale)
    end

    Pair = Data.define(
      :slug,
      :level,
      :words,
      :gists,
      :rules,
      :uses,
      :mistakes,
      :exercises,
      :reasons,
      :grammar,
      :links
    ) do
      include LessonData::Localized

      def to_param = slug

      def title = words.map(&:zh).join("、")

      def gist(locale) = pick(gists, locale)

      def rule(locale) = pick(rules, locale)

      def texts = words.map(&:zh)

      def tasks = exercises

      def grammar_lessons = grammar.filter_map { |slug| GrammarLessons.find(slug) }

      def matches?(needle) = texts.any? { |text| text.include?(needle) }

      def explain(exercise, locale)
        reason = reasons[exercise]
        return nil if reason.nil?

        CourseExplainer::Explanation.new(
          kind: "pair",
          zh: exercise.zh.sub(BLANK, exercise.right_option.to_s),
          reading: nil,
          body: pick(reason, locale),
          detail: nil,
          grammar: nil
        )
      end
    end

    BLANK = "＿＿"

    class << self
      def levels = payload[:levels]

      def for_word(text) = payload[:by_word].fetch(text.to_s, [])

      def for_words(texts) = Array(texts).flat_map { |text| for_word(text) }.uniq

      def for_grammar(slug) = payload[:by_grammar].fetch(slug.to_s, [])

      def for_link(type, ref) = payload[:by_link].fetch([type.to_s, ref.to_s], [])

      def related(pair) = for_words(pair.texts) - [pair]

      def search(query, limit: 6)
        needle = query.to_s.strip
        return [] if needle.empty?

        exact = for_word(needle)
        (exact + lessons.select { |pair| pair.matches?(needle) }).uniq.first(limit)
      end

      private

      def build(raw)
        pairs = Array(raw["pairs"]).map { |row| pair_from(row) }
        {
          lessons: pairs.freeze,
          by_slug: slug_index(pairs).freeze,
          levels: pairs.group_by(&:level).slice(*LEVELS).freeze,
          by_word: index_by_each(pairs, &:texts),
          by_grammar: index_by_each(pairs, &:grammar),
          by_link: index_by_each(pairs) { |pair| pair.links.map { |link| [link.type, link.ref] } }
        }
      end

      def index_by_each(pairs)
        pairs
          .flat_map { |pair| yield(pair).uniq.map { |key| [key, pair] } }
          .group_by(&:first)
          .transform_values { |rows| rows.map(&:last).freeze }
          .freeze
      end

      def pair_from(row)
        exercises = Array(row["drills"]).map { |drill| [exercise_from(drill), drill["why"]] }
        Pair.new(
          slug: row["slug"],
          level: row["level"],
          words: Array(row["words"]).map { |word| word_from(word) }.freeze,
          gists: Hash(row["gist"]).freeze,
          rules: Hash(row["rule"]).freeze,
          uses: Array(row["uses"]).map { |use| use_from(use) }.freeze,
          mistakes: Array(row["mistakes"]).map { |mistake| mistake_from(mistake) }.freeze,
          exercises: exercises.map(&:first).freeze,
          reasons: exercises.to_h.freeze,
          grammar: Array(row["grammar"]).freeze,
          links: Array(row["links"])
            .map { |link| CourseLessons::Link.new(type: link["type"].to_s, ref: link["ref"].to_s) }
            .freeze
        )
      end

      def word_from(row)
        zhuyin, pinyin = SpokenTones.pair(row["zh"], Zhuyin.from_pinyin(row["pinyin"]), row["pinyin"])
        Word.new(
          zh: row["zh"],
          pinyin:,
          zhuyin:,
          glosses: row.slice(*Locales::STORED).freeze
        )
      end

      def use_from(row)
        Use.new(
          word: row["word"],
          notes: row.slice(*Locales::STORED).freeze,
          examples: Array(row["examples"])
            .map { |example| Example.new(zh: example["zh"], translations: example.slice(*Locales::STORED).freeze) }
            .freeze
        )
      end

      def mistake_from(row)
        Mistake.new(wrong: row["wrong"], right: row["right"], notes: row.slice(*Locales::STORED).freeze)
      end

      def exercise_from(row)
        CourseLessons::Exercise.new(
          kind: "cloze",
          zh: row["zh"],
          gloss: row.slice(*Locales::STORED).freeze,
          options: Array(row["options"]).freeze,
          answer: row["answer"].to_i,
          chunks: [],
          order: [],
          pairs: []
        )
      end
    end
  end
end
