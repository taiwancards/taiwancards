# frozen_string_literal: true

module StudyHelper
  AUTOPLAY_MS = 500
  SPEECH_GOOD_AT = 72
  SPEECH_HARD_AT = 45
  SPLIT_MEANING_KINDS = %w[word character measure_word collocation].freeze
  SENSE_SEPARATOR = /;\s*/
  PROMPT_MEANING = "text-3xl font-medium"
  PROMPT_SENSES = "text-base text-muted-foreground"
  CONFUSABLE_SETS = 2
  OTHER_READINGS = 3
  ANSWER_MEANING = "text-xl"
  ANSWER_SENSES = "text-sm text-muted-foreground"

  FACET_ICONS = {
    "recognition" => :characters,
    "production" => :words,
    "reading" => :speaker,
    "listening" => :speaker,
    "tone" => :speaker,
    "writing" => :pencil
  }.freeze

  def facet_icon(facet)
    FACET_ICONS.fetch(facet.to_s, :study)
  end

  def study_card_kind(lexeme:, facet:, memory: nil)
    return :grammar if lexeme.grammar?

    case facet.to_s
    when "writing"
      Huayu::WritingTarget.new(lexeme).writable? ? :writing : :swipe
    when "tone"
      tone_card_kind(lexeme, memory)
    else
      :swipe
    end
  end

  def tone_card_kind(lexeme, memory)
    speech = voice_calibrated? && Huayu::PronunciationTarget.new(lexeme).syllables.any?
    quiz = Huayu::ToneQuiz.new(lexeme).available?
    return :swipe unless speech || quiz
    return :tone_speech if speech && (!quiz || memory&.reps.to_i.odd?)

    quiz ? :tone_quiz : :tone_speech
  end

  def card_example(lexeme)
    return nil unless lexeme.word?

    @card_examples ||= {}
    return @card_examples[lexeme.id] if @card_examples.key?(lexeme.id)

    @card_examples[lexeme.id] = Study::CardExample.for(lexeme, user: Current.user)
  end

  def meaning_senses(lexeme)
    meaning = lexeme.meaning.to_s.strip
    return [meaning].compact_blank unless SPLIT_MEANING_KINDS.include?(lexeme.kind)

    meaning.split(SENSE_SEPARATOR).map(&:strip).compact_blank
  end

  def main_reading(lexeme) = card_reading(lexeme.spoken_set.first)

  def other_readings(lexeme)
    main, *others = lexeme.reading_set
    return [] if others.empty?

    senses = lexeme.senses.group_by(&:reading)
    others
      .reject { |reading| reading["pinyin"] == main["pinyin"] }
      .filter_map { |reading|
        meaning = senses.fetch(reading["pinyin"], []).filter_map { |sense| sense.meaning(I18n.locale) }.first
        [card_reading(lexeme.spoken(reading)), unmarked_meaning(meaning, reading)] if meaning
      }
      .first(OTHER_READINGS)
  end

  def card_reading(reading) = reading.to_h.values_at("zhuyin", "pinyin").find(&:present?)

  def unmarked_meaning(meaning, reading)
    pinyin = reading["pinyin"]
    meaning.delete_prefix("(#{pinyin})").delete_prefix("(#{pinyin.delete(" ")})").strip
  end

  def cloze_text(sentence, word)
    sentence.text.gsub(word, "＿" * word.length)
  end
end
