# frozen_string_literal: true

module Huayu
  class WordProfile
    REDUNDANT_SOURCE = /\A(TBCL \d|TOCFL \S+|Textbook )/

    def initialize(lexeme, user:, twin: nil)
      @lexeme = lexeme
      @user = user
      @twin = twin
    end

    attr_reader :lexeme

    def content
      @content ||= richer_twin? ? @twin : lexeme
    end

    def meaning
      lexeme.meaning.presence || content.meaning
    end

    def readings
      @readings ||= lexeme.spoken_set
    end

    def reading_label
      readings
        .map { |reading| reading["zhuyin"].presence || lexeme.spelled_pinyin(reading) }
        .compact_blank
        .join(" · ")
    end

    def pinyin_label
      readings.map { |reading| lexeme.spelled_pinyin(reading) }.compact_blank.join(" · ")
    end

    def components
      @components ||= lexeme.components.to_a
    end

    def component_characters
      components.select(&:character?)
    end

    def component_words
      components.select { |part| part.word? || part.collocation? }
    end

    def memories
      @memories ||= lexeme.memories.owned_by(@user).index_by(&:facet)
    end

    def studied?
      memories.values.any? { |memory| memory.activated_at.present? }
    end

    SENTENCE_LIMIT = 8

    def sentences
      @sentences ||= ExampleSentences.readable(candidate_sentences)
    end

    def idiom_examples
      @idiom_examples ||= begin
        examples = Array(lexeme.data["chengyu_examples"]).index_with { |text| SenseCollocationGlosses.gloss(text) }
        examples.compact.presence || examples
      end
    end

    def candidate_sentences
      ExampleSentences.for_entry(content, user: @user, limit: SENTENCE_LIMIT)
    end

    COLLOCATION_LIMIT = 12

    def collocations
      @collocations ||= content
        .containers
        .where(kind: :collocation)
        .visible_to(@user)
        .curriculum_order
        .limit(COLLOCATION_LIMIT)
        .to_a
    end

    def senses
      @senses ||= content.senses.includes(examples: :lexeme).to_a
    end

    def translated_senses
      @translated_senses ||= senses.select { |sense| sense.meaning(I18n.locale).present? }
    end

    def sense_reading(sense)
      return nil if sense.reading.blank? || lexeme.reading_set.size < 2

      found = lexeme.reading_set.find { |reading| reading["pinyin"] == sense.reading }
      lexeme.spoken(found).to_h["zhuyin"].presence || lexeme.spelled_pinyin({"pinyin" => sense.reading})
    end

    def show_flat_meaning?
      translated_senses.empty?
    end

    APPEARS_IN_LIMIT = 8

    def appears_in
      @appears_in ||= SenseExample
        .where(lexeme_id: content.id)
        .includes(lexeme_sense: :lexeme)
        .limit(APPEARS_IN_LIMIT)
        .filter_map(&:lexeme_sense)
        .select { |sense| sense.lexeme && sense.lexeme.id != lexeme.id }
        .uniq(&:id)
    end

    REVISED_MIN_LEVEL = 3

    def sketch
      @sketch ||= WordSketch.for(content.text)
    end

    def revised_senses(level: nil)
      return [] if senses.any?
      return [] if level && level < REVISED_MIN_LEVEL

      MoeRevised.for(content.text).senses.reject { |sense| RevisedGlosses.withdrawn?(sense.gloss) }
    end

    def taiwan_specific?
      lexeme.data["taiwan_specific"].present?
    end

    def etymology
      sources = [character, lexeme, content].compact.uniq
      sources.each do |source|
        text = EtymologyTranslations.translated(source, "text")
        return text if text
      end

      sources
        .reject { |source| EtymologyTranslations.withheld?(source, "text") }
        .filter_map { |source| source.data["etymology_text"].presence }
        .first
    end

    def character
      return @character if defined?(@character)

      single = lexeme.text.length == 1 && !lexeme.character?
      @character = single ? Lexeme.find_by(kind: :character, text: lexeme.text) : nil
    end

    def pos
      lexeme.data["pos"].presence || content.data["pos"]
    end

    def sources
      lexeme.sources.grep_v(REDUNDANT_SOURCE)
    end

    def richer_twin?
      @twin.present? && @twin.senses.size > lexeme.senses.size
    end
  end
end
