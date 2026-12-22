# frozen_string_literal: true

module Huayu
  module CourseCast
    DATA = JsonData.new("huayu/course_cast.json", default: {}, watch: true)

    HAN = /\p{Han}/

    Member = Data.define(:zh, :zhuyin, :pinyin, :intros) do
      def intro(locale) = Locales.pick(intros, locale)

      def said = SpokenTones.pair(zh, zhuyin, pinyin)
    end

    Name = Data.define(:text, :who, :zhuyin, :pinyin) do
      def kind = :name

      def lexeme = nil

      def chars = []

      def said = SpokenTones.pair(text, zhuyin, pinyin)

      def reading(layer)
        syllables = said[%w[zhuyin pinyin].index(layer.to_s)].to_s.split
        text
          .scan(/\p{Han}|\P{Han}+/)
          .map { |part| part.match?(HAN) ? syllables.shift : part.strip }
          .compact_blank
          .join(" ")
      end
    end

    class << self
      def names
        value = DATA.value
        return @names if defined?(@names) && @source.equal?(value)

        @source = value
        @pattern = nil
        @names = speakers
          .select { |_label, row| row.is_a?(Hash) }
          .flat_map { |label, row|
            Array(row["names"]).map do |name|
              Name.new(text: name["zh"], who: label, zhuyin: name["zhuyin"], pinyin: name["pinyin"])
            end
          }
          .index_by(&:text)
          .freeze
      end

      def forms = names.keys

      def pattern
        known = names
        @pattern ||= Regexp.union(known.keys.sort_by { |form| -form.length }) if known.any?
      end

      def pieces(text)
        text = text.to_s
        splitter = pattern
        return [text] if splitter.nil? || !text.match?(splitter)

        text.split(/(#{splitter})/).reject(&:empty?).map { |part| names.fetch(part, part) }
      end

      def find(label)
        row = speakers[label.to_s]
        return nil unless row.is_a?(Hash)

        Member.new(
          zh: label.to_s,
          zhuyin: row["zhuyin"].presence,
          pinyin: row["pinyin"].presence,
          intros: row["intro"].is_a?(Hash) ? row["intro"].slice(*Locales::STORED) : {}
        )
      end

      def speakers = DATA.value.fetch("speakers", {})

      def first_lessons
        lessons = CourseLessons.lessons
        return @first_lessons if defined?(@first_lessons) && @lessons.equal?(lessons)

        @lessons = lessons
        @first_lessons = lessons
          .each_with_object({}) do |lesson, found|
            lesson.lines.each { |line| found[line.who] ||= lesson.number if line.who.present? }
          end
          .freeze
      end

      def newcomers(lesson)
        lesson
          .lines
          .map(&:who)
          .compact_blank
          .uniq
          .select { |who| first_lessons[who] == lesson.number && !CourseLessons.speaker(who)&.learner? }
      end

      def reset!
        DATA.reset!
        remove_instance_variable(:@first_lessons) if defined?(@first_lessons)
        remove_instance_variable(:@names) if defined?(@names)
        @pattern = nil
      end
    end
  end
end
