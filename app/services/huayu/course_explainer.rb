# frozen_string_literal: true

module Huayu
  class CourseExplainer
    NOISE = /[\p{P}\s]/
    BLANK = "＿＿"
    FORM_BREAK = %r{[、，,/]}
    SENTENCE_KINDS = %w[cloze reply order].freeze
    WORD_KINDS = %w[meaning word reading].freeze

    Explanation = Data.define(:kind, :zh, :reading, :body, :detail, :grammar)

    def initialize(lessons)
      @lessons = Array(lessons)
    end

    def call(exercise, locale)
      case exercise.kind
      when *WORD_KINDS
        word_note(word_of(exercise), locale)
      when "street"
        street_note(exercise, locale)
      when "situation"
        situation_note(exercise, locale)
      when *SENTENCE_KINDS
        sentence_note(exercise, locale)
      end
    end

    private

    def word_of(exercise)
      exercise.kind == "meaning" ? exercise.zh : exercise.right_option
    end

    def word_note(text, locale)
      word = words[text]
      return nil if word.nil?

      Explanation.new(
        kind: :word,
        zh: word.zh,
        reading: [word.zhuyin, word.pinyin].compact_blank.join(" · "),
        body: word.gloss(locale),
        detail: nil,
        grammar: nil
      )
    end

    def street_note(exercise, locale)
      said = exercise.right_option
      usage = usages.find { |entry| entry.pair? && (entry.street == said || entry.standard == exercise.zh) }
      usage && usage_note(usage, "#{usage.standard} → #{usage.street}", locale)
    end

    def situation_note(exercise, locale)
      said = normalize(exercise.right_option)
      usage = usages.max_by { |entry| matched_length(entry, said) }
      return usage_note(usage, usage.zh, locale) if usage && matched_length(usage, said).positive?

      grammar_note([exercise.right_option])
    end

    def usage_note(usage, heading, locale)
      Explanation.new(kind: :usage, zh: heading, reading: nil, body: usage.body(locale), detail: nil, grammar: nil)
    end

    def sentence_note(exercise, locale)
      named_grammar(exercise) ||
        grammar_note(sentences_of(exercise)) ||
        (word_note(exercise.right_option, locale) if exercise.kind == "cloze")
    end

    def named_grammar(exercise)
      lesson = exercise.grammar && GrammarLessons.find(exercise.grammar)
      lesson && grammar_explanation(lesson)
    end

    def sentences_of(exercise)
      case exercise.kind
      when "cloze"
        [exercise.zh.to_s.sub(BLANK, exercise.right_option.to_s)]
      when "reply"
        [exercise.right_option, exercise.zh]
      else
        [Array(exercise.chunks).join]
      end
    end

    def grammar_note(sentences)
      sentences.each do |sentence|
        lesson, line = lines[normalize(sentence)]
        next if line.nil?

        taught = line.grammar.filter_map { |slug| lesson.grammar_ref(slug)&.lesson }.first
        return grammar_explanation(taught) if taught
      end

      nil
    end

    def grammar_explanation(lesson)
      Explanation.new(kind: :grammar, zh: nil, reading: nil, body: nil, detail: nil, grammar: lesson)
    end

    def normalize(text) = text.to_s.gsub(NOISE, "")

    def matched_length(usage, said) = forms_of(usage).select { |form| said.include?(form) }.map(&:length).max.to_i

    def forms_of(usage)
      [usage.zh, usage.street].compact.flat_map { |text|
        text.split(FORM_BREAK)
      }.map { |form| normalize(form) }.compact_blank
    end

    def words
      @words ||= @lessons.flat_map(&:vocabulary).reverse.index_by(&:zh)
    end

    def usages
      @usages ||= @lessons.flat_map(&:usage)
    end

    def lines
      @lines ||= @lessons
        .flat_map { |lesson| lesson.parts.map { |line| [normalize(line.zh), [lesson, line]] } }
        .reverse
        .to_h
    end
  end
end
