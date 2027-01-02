# frozen_string_literal: true

module Huayu
  class CharacterProfile
    def initialize(lexeme, user:)
      @lexeme = lexeme
      @user = user
    end

    attr_reader :lexeme

    def readings
      @readings ||= lexeme.reading_set
    end

    def several_readings?
      readings.size > 1
    end

    REST = "rest"

    ReadingGroup = Data.define(:reading, :senses, :key, :words) do
      def words? = words.present? && words.total.positive?
    end

    def reading_groups
      senses = grouped_senses
      listed = readings.filter_map { |reading| reading["pinyin"].presence }

      groups = readings.each_with_index.map do |reading, index|
        key = reading["pinyin"]
        ReadingGroup.new(reading:, senses: senses.fetch(key, []), key: index.to_s, words: words(index.to_s).listing)
      end

      groups += senses
        .except(nil, *listed)
        .map { |key, extra| ReadingGroup.new(reading: {"pinyin" => key}, senses: extra, key: nil, words: nil) }

      if several_readings? || readings.empty?
        groups << ReadingGroup.new(reading: nil, senses: [], key: REST, words: words(REST).listing)
      end
      groups.reject { |group| group.senses.empty? && !group.words? }
    end

    def words(key)
      return CharacterWords.new(lexeme, user: @user) unless several_readings?
      return CharacterWords.new(lexeme, user: @user, except: readings.filter_map { |row| row["pinyin"] }) if key == REST

      CharacterWords.new(lexeme, user: @user, reading: readings.fetch(Integer(key, 10))["pinyin"])
    end

    def word_keys = several_readings? ? [*readings.each_index.map(&:to_s), REST] : ["0", REST]

    TOP_WORDS_LIMIT = 10

    def top_words(limit = TOP_WORDS_LIMIT)
      @top_words ||= lexeme.containing_words.visible_to(@user).frequency_order.limit(limit).to_a
    end

    def grouped_senses
      all = lexeme.senses.ordered.to_a
      return {readings.first&.dig("pinyin") => all} unless several_readings?

      all.group_by(&:reading)
    end

    SENTENCE_LIMIT = 10
    SENTENCE_FLOOR = 3

    def phrases
      @phrases ||= begin
        own = own_phrases
        enough = own.count { |sentence| ExampleSentences.translated?(sentence) } >= SENTENCE_FLOOR
        ExampleSentences.readable(enough ? own : with_borrowed(own))
      end
    end

    def own_phrases
      own = ExampleSentences.for_entry(lexeme, user: @user, limit: SENTENCE_LIMIT)
      own.empty? && standard_form ? ExampleSentences.for(standard_form, user: @user, limit: SENTENCE_LIMIT) : own
    end

    def with_borrowed(own)
      words = top_words
      return own if words.empty?

      borrowed = ExampleSentences.for(words, user: @user, limit: SENTENCE_LIMIT * 2)
      ExampleSentences.translated_first((own + borrowed).uniq).first(SENTENCE_LIMIT)
    end

    def standard_form
      return @standard_form if defined?(@standard_form)

      lead = VariantForms::FORMS.fetch(lexeme.text, [lexeme.text]).first
      @standard_form = lead == lexeme.text ? nil : Lexeme.visible_to(@user).find_by(kind: :character, text: lead)
    end

    def memories
      @memories ||= lexeme.memories.owned_by(@user).index_by(&:facet)
    end

    def studied?
      memories.values.any? { |memory| memory.activated_at.present? }
    end

    def etymology
      lexeme.data["etymology"]
    end

    def etymology_hint
      translated("hint") || (etymology&.dig("hint").presence unless withheld?("hint"))
    end

    def etymology_text
      translated("text") || (lexeme.data["etymology_text"].presence unless withheld?("text"))
    end

    def etymology_type
      kind = etymology&.dig("type").presence
      kind && I18n.t("characters.etymology_types.#{kind}", default: kind)
    end

    def taiwan_specific?
      lexeme.data["taiwan_specific"].present?
    end

    def radical
      lexeme.data["radical"]
    end

    def decomposition
      lexeme.data["decomposition"]
    end

    def strokes
      drawn_strokes || CnsStrokes.count(lexeme.text) || lexeme.data["strokes"]
    end

    def indexed_strokes
      indexed = CnsStrokes.count(lexeme.text)
      indexed if drawn_strokes && indexed && indexed != drawn_strokes
    end

    def moe_index
      lexeme.data["moe_index"]
    end

    def series
      @series ||= PhoneticSeries.containing(lexeme.text)
    end

    def confusable
      @confusable ||= ConfusableCharacters.for(lexeme.text)
    end

    def strokes_available?
      Huayu::StrokeData.has?(lexeme.text)
    end

    private

    def drawn_strokes
      return @drawn_strokes if defined?(@drawn_strokes)

      @drawn_strokes = StrokeData.count(lexeme.text)
    end

    def translated(field)
      EtymologyTranslations.translated(lexeme, field)
    end

    def withheld?(field)
      EtymologyTranslations.withheld?(lexeme, field)
    end
  end
end
