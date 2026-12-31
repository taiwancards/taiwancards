# frozen_string_literal: true

module Huayu
  class GrammarLessons
    extend LessonData

    DATA = JsonData.new("huayu/grammar_lessons.json", default: [], watch: true)

    Example = Data.define(:zh, :en, :ru, :vi, :de, :ind, :ja, :zhuyin, :pinyin, :sentence, :segments) do
      def translation(locale)
        Locales.sentence(
          Locales::STORED.index_with { |key| public_send(key) },
          Locales.known?(locale) ? locale : Locales::DEFAULT
        )
      end

      def annotated? = zhuyin.present?

      def chunks
        return [] if segments.empty?

        rest = zh.to_s
        parts = segments.flat_map do |segment|
          before, found, rest = rest.partition(segment)
          return segments if found.empty?

          [before, found]
        end

        [*parts, rest].reject(&:empty?)
      end

      def syllables = zhuyin.to_s.split(/[[:space:]]+/).reject(&:empty?)
    end

    Lesson = Data.define(
      :id,
      :slug,
      :pattern,
      :level,
      :head,
      :formula,
      :en,
      :ru,
      :vi,
      :de,
      :ind,
      :ja,
      :examples,
      :excluded,
      :supplementary,
      :glossary
    ) do
      def excluded? = excluded.present?

      def supplementary? = supplementary.present?

      def tasks = GrammarTasks.for_lesson(self)

      def reading(run) = SpokenTones.call(run, glossary[run])

      def exclusion_reason(locale)
        return nil if excluded.blank?

        excluded["reason_#{Locales.key(locale)}"].presence || excluded["reason_en"]
      end

      def title(locale) = text_for(locale, "title")

      def body(locale) = text_for(locale, "body")

      def tip(locale) = text_for(locale, "tip")

      def formula_for(locale)
        Locales.pick(formula, locale)
      end

      def to_param = slug

      def heads = head.to_s.split(/[·\s]+/).reject(&:empty?)

      private

      def text_for(locale, key)
        source = Locales.known?(locale) ? public_send(Locales.key(locale)) : en
        source[key].presence || Locales.fallback(en[key], locale)
      end
    end

    TOCFL_LEVELS = {"novice1" => 1, "novice2" => 2, "a1" => 3, "a2" => 4, "b1" => 5}.freeze

    class << self
      def all = lessons

      def level_for(tocfl) = TOCFL_LEVELS[tocfl.to_s.downcase]

      def taught = payload[:taught]

      def levels = payload[:levels]

      def find(param)
        value = param.to_s
        super || lessons.find { |lesson| lesson.heads.include?(value) || lesson.pattern == value }
      end

      def neighbors(lesson) = super(lesson, taught)

      def search(query, limit: 6)
        needle = query.to_s.strip.downcase
        return [] if needle.empty?

        lessons.select { |lesson| matches?(lesson, needle) }.first(limit)
      end

      def for_sentence(sentence)
        index = payload[:by_sentence]
        (index[sentence.public_id.to_s] + index[sentence.text.to_s]).uniq
      end

      def for_form(text)
        form = text.to_s
        return [] if form.empty?

        payload[:by_form].fetch(form, [])
      end

      private

      def form_index(taught)
        taught.each_with_object(Hash.new { |memo, key| memo[key] = [] }) do |lesson, index|
          lesson.head.to_s.scan(/\p{Han}+/).uniq.each { |form| index[form] << lesson }
        end
      end

      def sentence_index(taught)
        taught.each_with_object(Hash.new { |memo, key| memo[key] = [] }) do |lesson, index|
          lesson.examples.each do |example|
            [example.sentence, example.zh].compact_blank.each { |key| index[key] |= [lesson] }
          end
        end
      end

      def matches?(lesson, needle)
        return true if lesson.slug.include?(needle) || lesson.pattern.downcase.include?(needle)
        return true if lesson.heads.any? { |head| head.include?(needle) }
        return true if lesson.formula.values.any? { |text| text.to_s.downcase.include?(needle) }

        Locales::STORED.any? { |key| lesson.public_send(key)["title"].to_s.downcase.include?(needle) }
      end

      def build(rows)
        lessons = rows
          .map do |row|
            Lesson.new(
              id: row["id"],
              slug: row["slug"] || row["id"].to_s,
              pattern: row["pattern"],
              level: row["level"],
              head: row["head"],
              formula: row["formula"] || {},
              en: row["en"] || {},
              ru: row["ru"] || {},
              vi: row["vi"] || {},
              de: row["de"] || {},
              ind: row["ind"] || {},
              ja: row["ja"] || {},
              examples: Array(row["examples"]).map do |example|
                Example.new(
                  zh: example["zh"],
                  en: example["en"],
                  ru: example["ru"],
                  vi: example["vi"],
                  de: example["de"],
                  ind: example["ind"],
                  ja: example["ja"],
                  zhuyin: example["zhuyin"],
                  pinyin: example["pinyin"],
                  sentence: example["sentence"],
                  segments: Array(example["segments"])
                )
              end,
              excluded: row["excluded"],
              supplementary: row["supplementary"],
              glossary: row["glossary"] || {}
            )
          end
          .freeze
        taught = lessons.reject(&:excluded?).freeze
        {
          lessons: lessons,
          taught: taught,
          levels: taught.group_by(&:level).freeze,
          by_slug: slug_index(lessons).merge(lessons.index_by { |lesson| lesson.id.to_s }).freeze,
          by_form: form_index(taught).freeze,
          by_sentence: sentence_index(taught).tap { |index| index.default = [].freeze }.freeze
        }
      end
    end
  end
end
