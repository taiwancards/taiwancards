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

    ReadingGroup = Data.define(:reading, :senses, :words)

    def reading_groups(limit: nil)
      senses = grouped_senses
      words = grouped_words
      listed = readings.filter_map { |reading| reading["pinyin"].presence }

      groups = readings.map do |reading|
        key = reading["pinyin"]
        ReadingGroup.new(reading: reading, senses: senses.fetch(key, []), words: capped(words[key], limit))
      end

      groups += senses
        .except(nil, *listed)
        .map { |key, extra| ReadingGroup.new(reading: {"pinyin" => key}, senses: extra, words: []) }

      rest = capped(words[nil], limit)
      groups += [ReadingGroup.new(reading: nil, senses: [], words: rest)] if rest.any?
      groups.reject { |group| group.senses.empty? && group.words.empty? }
    end

    def capped(words, limit)
      words = words.to_a
      limit ? words.first(limit) : words
    end

    TOP_WORDS_LIMIT = 10

    def top_words(limit = TOP_WORDS_LIMIT)
      @top_words ||= lexeme.containing_words.visible_to(@user).frequency_order.limit(limit).to_a
    end

    def grouped_senses
      all = lexeme.senses.ordered.to_a
      return {readings.first&.dig("pinyin") => all} unless several_readings?

      all.group_by(&:reading)
    end

    def grouped_words
      lexeme
        .parent_links
        .where(parent_id: Lexeme.where(kind: :word).select(:id))
        .includes(:parent)
        .group_by(&:reading)
        .transform_values { |links| by_frequency(links.map(&:parent).uniq) }
    end

    def by_frequency(words)
      words.sort_by { |word| [word.data["freq_rank"] || Float::INFINITY, word.text] }
    end

    SENTENCE_LIMIT = 10
    SENTENCE_FLOOR = 3

    def phrases
      @phrases ||= begin
        own = own_phrases
        own.count { |sentence| ExampleSentences.translated?(sentence) } < SENTENCE_FLOOR ? with_borrowed(own) : own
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

    def etymology_translated?
      EtymologyTranslations.localized?(lexeme)
    end

    def etymology_source
      slug = lexeme.data["etymology_source"].presence
      return nil if slug.nil?

      @etymology_source ||= ContentSource.find_by(slug: slug)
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
