# frozen_string_literal: true

module Huayu
  class CourseLessons
    DATA = JsonData.new("huayu/course_lessons.json", default: {}, watch: true)

    extend LessonData

    REGISTERS = %w[standard spoken written].freeze
    TIERS = %w[list life later].freeze
    DECK_TIERS = %w[list life].freeze
    EXAM_PREFIX = "exam:"
    MEASURE_PREFERENCE = %w[measure_word word character collocation phrase].freeze
    WORD_PREFERENCE = %w[word collocation phrase character measure_word].freeze
    OWN_PAGES = %w[character measure_word].freeze
    HAN = /\p{Han}/

    Localized = LessonData::Localized

    module Translated
      def translations = Locales::STORED.to_h { |key| [key, public_send(key)] }

      def translated(locale) = Locales.pick(translations, locale)

      def translated_in(locale) = Locales.picked(translations, locale)
    end

    Line = Data.define(:who, :zh, :en, :ru, :vi, :de, :ind, :ja, :grammar) do
      include Localized
      include Translated

      def translation(locale) = translated(locale)
    end

    Word = Data.define(:zh, :zhuyin, :pinyin, :pos, :en, :ru, :vi, :de, :ind, :ja, :register, :tier, :form_of) do
      include Localized
      include Translated

      def gloss(locale) = translated(locale)

      def marked? = REGISTERS.include?(register) && register != "standard"

      def for_deck? = DECK_TIERS.include?(tier)

      def lexeme_key = [zh, CourseLessons.measure?(pos)]
    end

    GrammarRef = Data.define(:slug) do
      def lesson = GrammarLessons.find(slug)
    end

    Usage = Data.define(:zh, :street, :standard, :en, :ru, :vi, :de, :ind, :ja) do
      include Localized
      include Translated

      def body(locale) = translated(locale)

      def pair? = street.present? && standard.present?
    end

    Speaker = Data.define(:zh, :learner, :names) do
      include Localized

      def learner? = learner

      def label(locale) = pick(names, locale) || zh
    end

    CultureNote = Data.define(:slug, :texts) do
      include Localized

      def title(locale) = text(locale)["title"]

      def body(locale) = text(locale)["body"]

      def present_in?(locale) = title(locale).present? && body(locale).present?

      private

      def text(locale) = pick(texts, locale) || {}
    end

    Exercise = Data.define(:kind, :zh, :gloss, :options, :answer, :chunks, :order, :pairs, :grammar, :extras) do
      include Localized

      def initialize(kind:, zh:, gloss:, options:, answer:, chunks:, order:, pairs:, grammar: nil, extras: []) = super

      def tiles = chunks + extras

      def prompt(locale) = pick(gloss, locale)

      def prompt_in(locale) = Locales.picked(gloss, locale)

      def option_text(option, locale)
        option.is_a?(Hash) ? pick(option, locale) : option
      end

      def right_option = Array(options)[answer.to_i]
    end

    Lesson = Data.define(
      :slug,
      :number,
      :stage,
      :zh_title,
      :title,
      :situation,
      :say,
      :kind,
      :lines,
      :vocabulary,
      :grammar,
      :culture_note,
      :usage,
      :exercises
    ) do
      include Localized

      def to_param = slug

      def title_for(locale) = pick(title, locale)

      def title_in(locale) = Locales.picked(title, locale)

      def heading(locale)
        text = title_for(locale)
        text.present? ? CoursePersona.plain(text, title_in(locale)) : zh_title
      end

      def situation_for(locale) = pick(situation, locale)

      def situation_in(locale) = Locales.picked(situation, locale)

      def key_line = say && lines[say]

      def dialogue? = kind == "dialogue"

      def words = vocabulary.map(&:zh)

      def tiers = vocabulary.group_by(&:tier).sort_by { |tier, _| TIERS.index(tier) || TIERS.size }

      def grammar_ref(slug) = grammar.find { |ref| ref.slug == slug }

      def carrier(slug) = lines.find { |line| line.grammar.include?(slug) }
    end

    Stage = Data.define(:slug, :band, :order, :zh, :en, :ru, :vi, :de, :ind, :ja, :exam) do
      include Localized

      def to_param = slug

      def title(locale) = text(locale, "title") || slug

      def body(locale) = text(locale, "body")

      def exam_slug = "#{EXAM_PREFIX}#{slug}"

      private

      def text(locale, key)
        source = Locales::STORED.to_h { |stored| [stored, public_send(stored)[key]] }
        pick(source, locale)
      end
    end

    class << self
      def stages = payload[:stages]

      def by_stage = payload[:by_stage]

      def stage(slug) = stages.find { |entry| entry.slug == slug.to_s }

      def speaker(who) = payload[:speakers][who.to_s]

      def culture_notes = payload[:culture]

      def culture_note(slug) = payload[:culture_by_slug][slug.to_s]

      def lessons_with_note(note) = payload[:by_note].fetch(note.slug, [])

      def completion_slugs = lessons.map(&:slug) + stages.map(&:exam_slug)

      def measure?(pos) = pos.to_s.include?("m.w.")

      def taught_grammar(slug) = payload[:taught][:grammar][slug.to_s]

      def taught_character(text) = payload[:taught][:characters][text.to_s]

      def taught_word(spellings, page:, kinds:)
        words = payload[:taught][:words]
        [false, true]
          .select { |measure| page_of(resolve(measure, kinds)) == page_of(page) }
          .product(Array(spellings).uniq)
          .filter_map { |measure, text| words[[text, measure]] }
          .min_by(&:number)
      end

      def page_of(kind) = kind && (OWN_PAGES.include?(kind.to_s) ? kind.to_s : "word")

      def resolve(measure, kinds)
        present = kinds.map(&:to_s)
        (measure ? MEASURE_PREFERENCE : WORD_PREFERENCE).find { |kind| present.include?(kind) }
      end

      def lexemes_for(pairs, scope: Lexeme.all)
        pairs.uniq.group_by { |_zh, pos| measure?(pos) }.each_with_object({}) do |(measure, group), found|
          preference = measure ? MEASURE_PREFERENCE : WORD_PREFERENCE
          index = scope.where(kind: preference).index_by_spelling(group.map(&:first), preference:)
          group.each { |zh, _pos| found[[zh, measure]] = index[zh] if index[zh] }
        end
      end

      def beyond?(grade)
        top = stages.last && GrammarLessons.level_for(stages.last.slug)
        top.present? && grade.to_i > top
      end

      private

      def build(rows)
        notes = build_culture(rows)
        culture_by_slug = notes.index_by(&:slug).freeze
        lessons = build_lessons(rows, culture_by_slug)
        {
          stages: build_stages(rows),
          speakers: build_speakers(rows),
          culture: notes,
          culture_by_slug: culture_by_slug,
          lessons: lessons,
          by_slug: slug_index(lessons).freeze,
          by_stage: lessons.group_by(&:stage).freeze,
          by_note: lessons.select(&:culture_note).group_by { |lesson| lesson.culture_note.slug }.freeze,
          taught: build_taught(lessons)
        }.freeze
      end

      def build_taught(lessons)
        words = {}
        characters = {}
        grammar = {}
        lessons.each do |lesson|
          lesson.vocabulary.each do |word|
            words[word.lexeme_key] ||= lesson
            word.zh.scan(HAN).each { |char| characters[char] ||= lesson }
          end

          lesson.grammar.each { |ref| grammar[ref.slug] ||= lesson }
        end

        {words: words.freeze, characters: characters.freeze, grammar: grammar.freeze}.freeze
      end

      def build_stages(rows)
        Array(rows["stages"])
          .map do |row|
            Stage.new(
              slug: row["slug"],
              band: row["band"],
              order: row["order"].to_i,
              zh: row["zh"],
              en: row["en"] || {},
              ru: row["ru"] || {},
              vi: row["vi"] || {},
              de: row["de"] || {},
              ind: row["ind"] || {},
              ja: row["ja"] || {},
              exam: build_exercises(row, "exam")
            )
          end
          .sort_by(&:order)
          .freeze
      end

      def build_speakers(rows)
        rows
          .fetch("speakers", {})
          .to_h do |zh, row|
            [zh, Speaker.new(zh:, learner: row["learner"] == true, names: row.slice(*Locales::STORED).freeze)]
          end
          .freeze
      end

      def build_culture(rows)
        Array(rows["culture"])
          .map { |row| CultureNote.new(slug: row["slug"], texts: row.slice(*Locales::STORED).freeze) }
          .freeze
      end

      def build_lessons(rows, notes)
        Array(rows["lessons"]).map { |row| build_lesson(row, notes) }.sort_by(&:number).freeze
      end

      def build_lesson(row, notes)
        Lesson.new(
          slug: row["slug"],
          number: row["number"].to_i,
          stage: row["stage"],
          zh_title: row["zh_title"],
          title: row["title"] || {},
          situation: row["situation"] || {},
          say: row["say"]&.to_i,
          kind: row.dig("text", "kind") || "dialogue",
          lines: build_lines(row),
          vocabulary: build_vocabulary(row),
          grammar: Array(row["grammar"]).map { |ref| GrammarRef.new(slug: ref["slug"]) },
          culture_note: row["culture"].is_a?(String) ? notes[row["culture"]] : nil,
          usage: build_usage(row),
          exercises: build_exercises(row)
        )
      end

      def build_lines(row)
        Array(row.dig("text", "lines")).map do |line|
          Line.new(
            **translations(line),
            who: line["who"],
            zh: line["zh"],
            grammar: Array(line["grammar"]).freeze
          )
        end
      end

      def build_vocabulary(row)
        Array(row["vocabulary"]).map do |word|
          Word.new(
            **translations(word),
            zh: word["zh"],
            zhuyin: word["zhuyin"],
            pinyin: word["pinyin"],
            pos: word["pos"],
            register: word["register"] || "standard",
            tier: TIERS.include?(word["tier"]) ? word["tier"] : TIERS.first,
            form_of: word["form_of"].presence
          )
        end
      end

      def build_usage(row)
        Array(row["usage"]).map do |entry|
          Usage.new(
            **translations(entry),
            zh: entry["zh"],
            street: entry["street"].presence,
            standard: entry["standard"].presence
          )
        end
      end

      def translations(row) = Locales::STORED.to_h { |key| [key.to_sym, row[key]] }

      def build_exercises(row, key = "exercises")
        Array(row[key]).map do |exercise|
          Exercise.new(
            kind: exercise["kind"],
            zh: exercise["zh"],
            gloss: exercise["gloss"] || {},
            options: exercise["options"] || [],
            answer: exercise["answer"],
            chunks: exercise["chunks"] || [],
            order: exercise["order"] || [],
            pairs: exercise["pairs"] || [],
            grammar: exercise["grammar"].presence,
            extras: exercise["extras"] || []
          )
        end
      end
    end
  end
end
