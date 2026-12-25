# frozen_string_literal: true

module Huayu
  class CangjieLessons
    extend LessonData

    DATA = JsonData.new("huayu/cangjie_lessons.json", default: {}, watch: true)
    LADDER = "novice"
    CUT = "head-body"

    Lesson = Data.define(
      :id,
      :slug,
      :stage,
      :key,
      :letter,
      :title,
      :lede,
      :blocks,
      :words,
      :quiz,
      :index,
      :taught
    ) do
      def to_param = slug
      def letter? = key.present?
      def ladder? = slug == LADDER
      def cuts? = id >= CangjieLessons.find(CUT).id
      def names?(rule) = id >= CangjieLessons.find(CangjieLessons.rule_lessons.fetch(rule)).id

      def title_for(locale) = CangjieLessons.text(title, locale)
      def teaches?(code) = code.present? && code.each_char.all? { |key| taught.include?(key) }
    end

    Group = Data.define(:id, :zh, :keys, :names) do
      def name(locale) = Locales.pick(names, locale)
    end

    class << self
      def all = lessons
      def stages = payload[:stages]
      def groups = payload[:groups]
      def core = payload[:core]
      def exam = payload[:exam]
      def top = payload[:top]
      def chars = payload[:chars]
      def rules = payload[:rules]
      def rule_lessons = payload[:rule_lessons]
      def confusables = payload[:confusables]
      def by_stage = payload[:by_stage]
      def for_key(key) = payload[:by_key][key.to_s]
      def group_for(key) = groups.find { |group| group.keys.include?(key.to_s) }

      def stage_name(stage, locale)
        text(stages.find { |item| item["id"] == stage.to_s }, locale)
      end

      def text(row, locale = I18n.locale) = pick(row, locale)

      def code_of(char) = chars.dig(char, "codes", 0) || payload[:codes][char]

      def lesson_for_code(code) = lessons.find { |lesson| lesson.teaches?(code) }

      def characters_in(lesson)
        found = [lesson.blocks, lesson.words, lesson.quiz].flat_map { |part| gather(part) }
        found.concat(top) if lesson.ladder?
        found.uniq.select { |char| chars.key?(char) }
      end

      private

      def gather(node)
        case node
        when Array
          node.flat_map { |item| gather(item) }
        when Hash
          mentioned(node) + node.values.grep(Enumerable).flat_map { |item| gather(item) }
        else
          []
        end
      end

      def mentioned(row)
        [row["char"], row["from"], *row["chars"], *(row["text"].chars if row["text"].is_a?(String))].compact
      end

      def build(raw)
        rows = Array(raw["lessons"]).map { |row| build_lesson(row) }.freeze
        {
          stages: Array(raw["stages"]).freeze,
          groups: Array(raw["groups"])
            .map { |row|
              Group.new(id: row["id"], zh: row["zh"], keys: row["keys"], names: row.slice(*Locales::STORED))
            }
            .freeze,
          core: Array(raw["core"]).freeze,
          exam: Array(raw["exam"]).freeze,
          top: Array(raw["top"]).freeze,
          chars: raw["chars"].to_h.freeze,
          rules: raw["rules"].to_h.freeze,
          rule_lessons: raw["rule_lessons"].to_h.freeze,
          confusables: Array(raw["confusables"]).freeze,
          codes: rows.flat_map(&:index).to_h { |row| row.values_at("char", "code") }.freeze,
          lessons: rows,
          by_slug: slug_index(rows).merge(rows.index_by { |lesson| lesson.id.to_s }).freeze,
          by_key: rows.select(&:letter?).index_by(&:key).freeze,
          by_stage: rows.group_by(&:stage).freeze
        }
      end

      def build_lesson(row)
        Lesson.new(
          id: row["id"],
          slug: row["slug"],
          stage: row["stage"],
          key: row["key"],
          letter: row["letter"],
          title: row["title"] || {},
          lede: row["lede"] || {},
          blocks: Array(row["blocks"]).freeze,
          words: Array(row["words"]).freeze,
          quiz: Array(row["quiz"]).freeze,
          index: Array(row["index"]).freeze,
          taught: row["taught"].to_s
        )
      end
    end
  end
end
