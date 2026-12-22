# frozen_string_literal: true

module Huayu
  class CourseLessons
    DATA = JsonData.new("huayu/course_lessons.json", default: {}, watch: true)
    TASK_KEYS = JsonData.new("huayu/course_task_keys.json", default: {}, watch: true)

    extend LessonData

    REGISTERS = %w[standard spoken written].freeze
    TIERS = %w[list life later].freeze
    DECK_TIERS = %w[list life].freeze
    EXAM_PREFIX = "exam:"
    MEASURE_PREFERENCE = %w[measure_word word character collocation phrase].freeze
    WORD_PREFERENCE = %w[word collocation phrase character measure_word].freeze
    OWN_PAGES = %w[character measure_word].freeze
    HAN = /\p{Han}/
    TABS = %w[text culture words grammar exercises].freeze
    SECONDS_PER_TASK = 50
    MINUTES_STEP = 5
    DRILL_KINDS = %w[cloze order].freeze

    def self.task_key(prefix, *parts)
      key = "#{prefix}#{Zlib.crc32(parts.to_json).to_s(36)}"
      TASK_KEYS.value.fetch(key, key)
    end

    Localized = LessonData::Localized

    module Translated
      def translations = Locales::STORED.to_h { |key| [key, public_send(key)] }

      def translated(locale) = Locales.pick(translations, locale)

      def translated_in(locale) = Locales.picked(translations, locale)
    end

    Line = Data.define(:role, :who, :zh, :value, :en, :ru, :vi, :de, :ind, :ja, :grammar, :details) do
      include Localized
      include Translated

      def initialize(zh:, role: "line", who: nil, value: nil, grammar: [], details: {}, **translations)
        super(
          role:,
          who:,
          zh:,
          value:,
          grammar:,
          details:,
          **Locales::STORED.to_h { |key| [key.to_sym, nil] },
          **translations
        )
      end

      def translation(locale) = translated(locale)

      def texts = [zh, value].compact_blank

      def holds?(gap) = gap.present? && texts.any? { |text| text.include?(gap) }

      def gapped(gap)
        return self unless holds?(gap)

        zh.to_s.include?(gap) ? with(zh: CourseBlocks.gapped(zh, gap)) : with(value: CourseBlocks.gapped(value, gap))
      end

      def detail(key) = details[key]
    end

    Gloss = Data.define(:zh, :en, :ru, :vi, :de, :ind, :ja) do
      include Localized
      include Translated
    end

    Block = Data.define(:kind, :register, :style, :details, :parts, :glosses) do
      include Localized

      def speech? = CourseBlocks::SPEECH.include?(kind)

      def dialogue? = kind == "dialogue"

      def detail(key) = details[key]

      def caption(key, locale) = pick(details[key], locale)

      def part(role) = parts.find { |part| part.role == role }

      def parts_of(role) = parts.select { |part| part.role == role }
    end

    Link = Data.define(:type, :ref)

    Word = Data.define(:zh, :zhuyin, :pinyin, :pos, :en, :ru, :vi, :de, :ind, :ja, :register, :tier, :form_of) do
      include Localized
      include Translated

      def gloss(locale) = translated(locale)

      def marked? = REGISTERS.include?(register) && register != "standard"

      def for_deck? = DECK_TIERS.include?(tier)

      def lexeme_key = [zh, CourseLessons.measure?(pos)]
    end

    GrammarRef = Data.define(:slug, :drills) do
      def initialize(slug:, drills: []) = super

      def lesson = GrammarLessons.find(slug)
    end

    Check = Data.define(:zh, :answer, :en, :ru, :vi, :de, :ind, :ja) do
      include Localized
      include Translated

      def key = CourseLessons.task_key("c", zh, answer)
    end

    Retelling = Data.define(:lines, :bank) do
      def answers = lines.flat_map { |line| Textbook::Cloze.answers(line.zh) }

      def key = CourseLessons.task_key("r", lines.map(&:zh))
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

    Exercise = Data.define(
      :kind,
      :zh,
      :gloss,
      :options,
      :answer,
      :chunks,
      :order,
      :pairs,
      :grammar,
      :extras,
      :target,
      :accept,
      :tail
    ) do
      include Localized

      def initialize(
        kind:,
        zh:,
        gloss:,
        options:,
        answer:,
        chunks:,
        order:,
        pairs:,
        grammar: nil,
        extras: [],
        target: nil,
        accept: [],
        tail: nil
      ) = super

      def tiles = chunks + extras

      def key = CourseLessons.task_key("t", kind, zh, options, chunks, pairs)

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
      :blocks,
      :vocabulary,
      :grammar,
      :culture_note,
      :links,
      :recycle,
      :usage,
      :exercises,
      :checks,
      :retelling
    ) do
      include Localized

      def initialize(checks: [], retelling: nil, **fields) = super

      def to_param = slug

      def taught_grammar = grammar.select(&:lesson)

      def drills = taught_grammar.flat_map(&:drills)

      def tasks = [*checks, *drills, *retelling, *exercises]

      def task_count = tasks.size

      def minutes = (task_count * SECONDS_PER_TASK / 60.0 / MINUTES_STEP).ceil * MINUTES_STEP

      def task_keys = tasks.map(&:key)

      def counted_tasks = [*retelling, *exercises].presence || tasks

      def counted_keys = counted_tasks.map(&:key).uniq

      def answered(answers)
        keys = task_keys.to_set
        Hash(answers).count { |key, _| keys.include?(key) }
      end

      def counted_answers(answers) = counted_keys.count { |key| answers.key?(key) }

      def counts?(answers) = counted_keys.any? && counted_keys.all? { |key| answers.key?(key) }

      def tabs(culture: true)
        TABS.select do |tab|
          case tab
          when "culture"
            culture
          when "words"
            vocabulary.any?
          when "grammar"
            taught_grammar.any?
          else
            true
          end
        end
      end

      def title_for(locale) = pick(title, locale)

      def title_in(locale) = Locales.picked(title, locale)

      def heading(locale)
        text = title_for(locale)
        text.present? ? CoursePersona.plain(text, title_in(locale)) : zh_title
      end

      def situation_for(locale) = pick(situation, locale)

      def situation_in(locale) = Locales.picked(situation, locale)

      def key_line = part_at(say)

      def dialogue? = blocks.all?(&:dialogue?)

      def lines = blocks.select(&:speech?).flat_map(&:parts)

      def parts = blocks.flat_map(&:parts)

      def texts = parts.flat_map(&:texts).uniq

      def part_at(target) = target && blocks[target.block]&.parts&.[](target.line)

      def target_of(exercise) = exercise.target || located(exercise)

      def context(target, size)
        part = part_at(target)
        return [] if part.nil?

        blocks[target.block].parts[[target.line - size + 1, 0].max..target.line]
      end

      def culture_slugs = [culture_note&.slug, *links.select { |link| link.type == "culture" }.map(&:ref)].compact.uniq

      def words = vocabulary.map(&:zh)

      def tiers = vocabulary.group_by(&:tier).sort_by { |tier, _| TIERS.index(tier) || TIERS.size }

      def grammar_ref(slug) = grammar.find { |ref| ref.slug == slug }

      def carrier(slug) = parts.find { |line| line.grammar.include?(slug) }

      private

      def located(exercise)
        blocks.each_with_index do |block, at|
          line = block.parts.index { |part| matches?(part, exercise) }
          return CourseBlocks::Target.new(block: at, line:, lesson: slug) if line
        end

        nil
      end

      def matches?(part, exercise)
        return part.zh == exercise.zh unless exercise.kind == "cloze"

        gap = exercise.right_option.to_s
        part.holds?(gap) && part.texts.any? { |text| CourseBlocks.gapped(text, gap) == exercise.zh }
      end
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
          by_note: by_note(lessons),
          taught: build_taught(lessons)
        }.freeze
      end

      def by_note(lessons)
        lessons
          .flat_map { |lesson| lesson.culture_slugs.map { |slug| [slug, lesson] } }
          .group_by(&:first)
          .transform_values { |pairs| pairs.map(&:last) }
          .freeze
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
          say: CourseBlocks.target(row["say"]),
          blocks: build_blocks(row),
          vocabulary: build_vocabulary(row),
          grammar: build_grammar(row),
          culture_note: row["culture"].is_a?(String) ? notes[row["culture"]] : nil,
          links: Array(row["links"]).map { |link| Link.new(type: link["type"].to_s, ref: link["ref"].presence) }.freeze,
          recycle: Array(row["recycle"]).freeze,
          usage: build_usage(row),
          exercises: build_exercises(row),
          checks: build_checks(row),
          retelling: build_retelling(row)
        )
      end

      def build_grammar(row)
        Array(row["grammar"]).map do |ref|
          drills = Array(ref["drills"]).each_with_index.filter_map do |drill, at|
            build_drill(drill, ref["slug"], "#{row["slug"]} #{ref["slug"]} #{at}")
          end

          GrammarRef.new(slug: ref["slug"], drills: drills.freeze)
        end
      end

      def build_drill(drill, slug, seed)
        gloss = drill.slice(*Locales::STORED).freeze
        case drill["kind"]
        when "cloze"
          answers = Textbook::Cloze.answers(drill["zh"])
          return nil unless answers.size == 1

          options = Textbook::Exercise.shuffle([answers.first, *Array(drill["wrong"])], seed) { false }
          Exercise.new(
            kind: "cloze",
            zh: drill["zh"].sub(/\[[^\[\]]*\]/, CourseTasks::BLANK),
            gloss:,
            options:,
            answer: options.index(answers.first),
            chunks: [],
            order: [],
            pairs: [],
            grammar: slug
          )
        when "order"
          chunks = Array(drill["chunks"])
          return nil if chunks.empty?

          extras = Array(drill["extras"])
          solved = (0...chunks.size).to_a
          Exercise.new(
            kind: "order",
            zh: nil,
            gloss:,
            options: [],
            answer: nil,
            chunks:,
            order: Textbook::Exercise.shuffle((0...(chunks.size + extras.size)).to_a, seed) { |order|
              order.first(chunks.size) == solved
            },
            pairs: [],
            grammar: slug,
            extras:,
            accept: Array(drill["accept"]).map { |chunked| Array(chunked).join },
            tail: drill["tail"].presence
          )
        end
      end

      def build_checks(row)
        Array(row["checks"]).map do |check|
          Check.new(**translations(check), zh: check["zh"].to_s, answer: check["answer"] == true)
        end
      end

      def build_retelling(row)
        source = row["retelling"]
        return nil unless source.is_a?(Hash)

        lines = Array(source["lines"]).map { |line| Gloss.new(**translations(line), zh: line["zh"].to_s) }
        answers = lines.flat_map { |line| Textbook::Cloze.answers(line.zh) }
        return nil if answers.empty?

        bank = Array(source["bank"])
        Retelling.new(
          lines: lines.freeze,
          bank: Textbook::Exercise.shuffle(bank, "#{row["slug"]} retelling") { |order|
            order.first(answers.size) == answers
          }
        )
      end

      def build_blocks(row)
        CourseBlocks
          .blocks(row["text"])
          .map do |block|
            Block.new(
              kind: block["kind"].to_s,
              register: CourseBlocks.register(block),
              style: block["style"].presence,
              details: block
                .except(*CourseBlocks::PARTS.fetch(block["kind"].to_s, {}).keys, "kind", "register", "style", "glosses")
                .freeze,
              parts: CourseBlocks.parts(block).map { |part| build_line(part) }.freeze,
              glosses: Array(block["glosses"]).map { |gloss| Gloss.new(**translations(gloss), zh: gloss["zh"]) }.freeze
            )
          end
          .freeze
      end

      def build_line(part)
        Line.new(
          **translations(part),
          role: part["role"],
          who: part["who"],
          zh: part["zh"],
          value: part["value"].presence,
          grammar: Array(part["grammar"]).freeze,
          details: part.except("role", "who", "zh", "value", "grammar", *Locales::STORED).freeze
        )
      end

      def build_vocabulary(row)
        Array(row["vocabulary"]).map do |word|
          zhuyin, pinyin = SpokenTones.pair(word["zh"], word["zhuyin"], word["pinyin"])
          Word.new(
            **translations(word),
            zh: word["zh"],
            zhuyin:,
            pinyin:,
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

      def prompt(exercise)
        return exercise["zh"] unless exercise["kind"] == "reading"

        word = Array(exercise["options"])[exercise["answer"].to_i]
        SpokenTones.pair(word, exercise["zh"], nil).first
      end

      def build_exercises(row, key = "exercises")
        Array(row[key]).map do |exercise|
          Exercise.new(
            kind: exercise["kind"],
            zh: prompt(exercise),
            gloss: exercise["gloss"] || {},
            options: exercise["options"] || [],
            answer: exercise["answer"],
            chunks: exercise["chunks"] || [],
            order: exercise["order"] || [],
            pairs: exercise["pairs"] || [],
            grammar: exercise["grammar"].presence,
            extras: exercise["extras"] || [],
            target: CourseBlocks.target(exercise["target"])
          )
        end
      end
    end
  end
end
