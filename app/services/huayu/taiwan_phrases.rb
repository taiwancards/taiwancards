# frozen_string_literal: true

module Huayu
  class TaiwanPhrases
    PATH = AppData.path("huayu/taiwan_phrases.json")
    SLOT = /\{([^}]+)\}/
    ROLES = %w[you staff].freeze

    Scene = Data.define(:id, :zh, :domain, :position, :names) do
      def name(locale) = Locales.pick(names, locale)
    end

    Option = Data.define(:text, :pinyin, :names) do
      def name(locale) = Locales.pick(names, locale)
    end

    Slot = Data.define(:id, :names, :options) do
      def name(locale) = Locales.pick(names, locale)

      def closed? = options.any?
    end

    Line = Data.define(:zh, :names) do
      def mandarin = CoursePersona.plain(zh, CoursePersona::MANDARIN)

      def name(locale) = Locales.pick(names, locale)
    end

    Choice = Data.define(:zh, :names, :correct, :why, :note) do
      def mandarin = CoursePersona.plain(zh, CoursePersona::MANDARIN)

      def name(locale) = Locales.pick(names, locale)

      def correct? = correct

      def why_for(locale) = Locales.pick(why, locale)

      def note_for(locale) = Locales.pick(note, locale)
    end

    Step = Data.define(:says, :goal, :choices) do
      def goal_for(locale) = goal && Locales.pick(goal, locale)

      def choice? = choices.any?
    end

    Dialogue = Data.define(:scene, :partner, :titles, :settings, :steps) do
      def title(locale) = Locales.pick(titles, locale)

      def setting(locale) = Locales.pick(settings, locale)

      def chinese = steps.flat_map { |step| [step.says&.mandarin, *step.choices.map(&:mandarin)] }.compact

      def questions = steps.count(&:choice?)
    end

    Pattern = Data.define(
      :id,
      :scene,
      :role,
      :level,
      :text,
      :pinyin,
      :zhuyin,
      :links,
      :replies,
      :avoid,
      :names,
      :notes
    ) do
      def name(locale) = Locales.pick(names, locale)

      def note(locale) = Locales.pick(notes, locale)

      def staff? = role == "staff"

      def parts = text.split(SLOT).each_slice(2).map { |literal, name| [literal, name] }

      def slots = text.scan(SLOT).flatten

      def literal = text.gsub(SLOT, " ")
    end

    class << self
      def scenes = payload[:scenes]

      def scene(id) = payload[:by_scene][id.to_s]

      def patterns(scene: nil, role: nil, level: nil)
        found = scene ? Array(payload[:grouped][scene.to_s]) : payload[:patterns]
        found = found.select { |pattern| pattern.role == role.to_s } if role
        found = found.select { |pattern| pattern.level <= level } if level
        found
      end

      def slot(id) = payload[:slots][id.to_s]

      def counts = payload[:counts]

      def dialogue(scene) = payload[:dialogues][scene.to_s]

      def for_lexeme(text) = Array(payload[:index][text.to_s])

      def available? = payload[:patterns].any?

      def size = payload[:patterns].length

      def reset! = @payload = nil

      private

      def payload
        @payload ||= build(load)
      end

      def load
        PATH.exist? ? JSON.parse(PATH.read) : {}
      rescue JSON::ParserError
        {}
      end

      def build(raw)
        scenes = Array(raw["scenes"]).map { |row| scene_from(row) }
        slots = Array(raw["slots"]).to_h { |row| [row["id"], slot_from(row)] }
        patterns = Array(raw["patterns"]).map { |row| pattern_from(row) }
        grouped = patterns.group_by(&:scene)

        {
          scenes: scenes.sort_by(&:position).freeze,
          by_scene: scenes.index_by(&:id).freeze,
          slots: slots.freeze,
          patterns: patterns.freeze,
          grouped: grouped.freeze,
          counts: grouped.transform_values(&:length).tap { |row| row.default = 0 }.freeze,
          index: index_for(patterns, slots).freeze,
          dialogues: Array(raw["dialogues"]).to_h { |row| [row["scene"], dialogue_from(row)] }.freeze
        }
      end

      def scene_from(row)
        Scene.new(
          id: row["id"],
          zh: row["zh"],
          domain: row["domain"],
          position: row["position"].to_i,
          names: row.slice(*Locales::STORED).freeze
        )
      end

      def slot_from(row)
        Slot.new(
          id: row["id"],
          names: row.slice(*Locales::STORED).freeze,
          options: Array(row["options"])
            .map { |option|
              Option.new(text: option["text"], pinyin: said(option), names: option.slice(*Locales::STORED).freeze)
            }
            .freeze
        )
      end

      def pattern_from(row)
        Pattern.new(
          id: row["id"],
          scene: row["scene"],
          role: ROLES.include?(row["role"]) ? row["role"] : ROLES.first,
          level: row["level"].to_i,
          text: row["text"],
          pinyin: said(row),
          zhuyin: SpokenTones.pair(row["text"], reading(row["pinyin"]), nil).first,
          links: Array(row["links"]).freeze,
          replies: Array(row["replies"]).freeze,
          avoid: row["avoid"]&.freeze,
          names: row.slice(*Locales::STORED).freeze,
          notes: Locales::STORED.to_h { |key| [key, row["note_#{key}"]] }.compact.freeze
        )
      end

      def dialogue_from(row)
        Dialogue.new(
          scene: row["scene"],
          partner: line_from(row["partner"]),
          titles: Hash(row["title"]).freeze,
          settings: Hash(row["setting"]).freeze,
          steps: Array(row["steps"]).map { |step| step_from(step) }.freeze
        )
      end

      def step_from(row)
        Step.new(
          says: row["says"] && line_from(row["says"]),
          goal: row["goal"]&.freeze,
          choices: Array(row["choices"]).map { |choice| choice_from(choice) }.freeze
        )
      end

      def choice_from(row)
        Choice.new(
          zh: row["zh"],
          names: row.slice(*Locales::STORED).freeze,
          correct: row["correct"] == true,
          why: Hash(row["why"]).freeze,
          note: Hash(row["note"]).freeze
        )
      end

      def line_from(row) = Line.new(zh: row["zh"], names: row.slice(*Locales::STORED).freeze)

      def said(row) = SpokenTones.pair(row["text"], nil, row["pinyin"]).last

      SPOKEN = /[^\p{Latin}\p{Mn}' ]+/

      def reading(pinyin)
        cleaned = pinyin.to_s.gsub(SPOKEN, " ").squeeze(" ").strip
        return nil if cleaned.blank?

        Zhuyin.from_pinyin(cleaned)
      end

      def index_for(patterns, slots)
        index = {}
        patterns.each do |pattern|
          keys = pattern.links.dup
          pattern.slots.each { |name| keys.concat(Array(slots[name]&.options).map(&:text)) }
          keys.uniq.each { |key| (index[key] ||= []) << pattern }
        end

        index.transform_values(&:freeze)
      end
    end
  end
end
