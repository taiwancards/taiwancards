# frozen_string_literal: true

module Huayu
  class WordPairCourse
    STAGE_BANDS = {"novice1" => 0, "novice2" => 0, "a1" => 1, "a2" => 2, "b1" => 3}.freeze
    EARLIEST_BANDS = {"A1" => 0, "A2" => 1, "B1" => 2, "B2" => 3}.freeze

    Entry = Data.define(:word, :lesson)

    class << self
      def for_lesson(lesson) = index[:by_lesson].fetch(lesson.slug, [])

      def entries_for(pair) = index[:by_pair].fetch(pair.slug, [])

      private

      def index
        source = [WordPairs.lessons, CourseLessons.lessons]
        return @index if @source&.zip(source)&.all? { |before, now| before.equal?(now) }

        @source = source
        @index = build(*source)
      end

      def build(pairs, lessons)
        first = first_lessons(lessons)
        order = lessons.each_with_index.to_h { |lesson, at| [lesson.slug, at] }
        by_pair = pairs.to_h { |pair| [pair.slug, entries(pair, first)] }
        by_lesson = pairs.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |pair, found|
          home = home_of(pair, by_pair[pair.slug], order)
          found[home.slug] << pair if home
        end

        by_lesson.default_proc = nil
        {by_pair: by_pair.freeze, by_lesson: by_lesson.freeze}
      end

      def first_lessons(lessons)
        lessons.each_with_object({}) do |lesson, first|
          lesson.vocabulary.each { |word| first[word.zh] ||= lesson }
        end
      end

      def entries(pair, first)
        pair.texts.filter_map { |text| Entry.new(word: text, lesson: first[text]) if first[text] }.freeze
      end

      def home_of(pair, entries, order)
        second = entries.map(&:lesson).sort_by { |lesson| order.fetch(lesson.slug) }.second
        return second if second

        only = entries.first&.lesson
        only if only && STAGE_BANDS.fetch(only.stage, 0) >= EARLIEST_BANDS.fetch(pair.level)
      end
    end
  end
end
