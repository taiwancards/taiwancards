# frozen_string_literal: true

module Textbook
  class LexemeImporter
    HAN = /\p{Han}/
    ASIDE = /[()（）=＝]/

    def initialize(progress: nil)
      @progress = progress || -> (*) {}
      @upserter = Lexemes::Upserter.new
      @characters = {}
    end

    def call
      @sentence_texts = []
      @phrase_texts = Set.new
      lessons = TextbookLesson.ordered.to_a
      lessons.each_with_index do |lesson, index|
        import_lesson(lesson)
        @progress.call(:lesson, index + 1, lessons.size)
      end

      %i[cleanup_stale_sentences retire_stale_phrases link_phrases_to_words
         aggregate_character_readings].each do |phase|
        @progress.call(:phase, phase, nil)
        send(phase)
      end

      stats
    end

    private

    def import_lesson(lesson)
      collection = collection_for(lesson)
      position = 0
      lesson.vocabulary.each do |entry|
        import_entry(lesson, entry).each do |lexeme|
          collection.add_lexeme(lexeme, position:)
          position += 1
        end
      end

      collection.update!(items_count: collection.collection_items.count)
      import_sentences(lesson)
    end

    def import_sentences(lesson)
      source = "Textbook #{lesson.label}"
      Textbook::SentenceExtractor.new.call(lesson).each do |sentence|
        text = sentence["traditional"]
        meanings = {"en" => sentence["meaning_en"], "ru" => sentence["meaning_ru"]}.compact_blank
        is_sentence = sentence["sentence"]
        data = is_sentence ? {"sentence" => true} : {}
        lexeme = @upserter.phrase(text, meanings:, source:, data:)
        demote_to_collocation(lexeme) unless is_sentence
        @upserter.link(lexeme, characters_of(text, source))
        @sentence_texts << text if is_sentence
        @phrase_texts << lexeme.text
      end
    end

    def demote_to_collocation(lexeme)
      return unless lexeme.data["sentence"]

      lexeme.update!(data: lexeme.data.except("sentence"))
    end

    def cleanup_stale_sentences
      valid = @sentence_texts.to_set
      Lexeme
        .where(kind: :phrase)
        .where("data ->> 'sentence' = 'true'")
        .find_each do |phrase|
          next if valid.include?(phrase.text)

          phrase.update!(data: phrase.data.except("sentence"))
        end
    end

    def retire_stale_phrases
      Lexeme
        .where(kind: :phrase)
        .where.not("jsonb_exists(lexemes.data, 'drill')")
        .where("lexemes.sources::text LIKE ?", "%\"Textbook B%")
        .find_each { |phrase| phrase.destroy! unless @phrase_texts.include?(phrase.text) }
    end

    def import_entry(lesson, entry)
      Spellings.of(entry["traditional"]).map do |text|
        import_spelling(lesson, entry.merge(entry.dig("variants", text) || {}), text)
      end
    end

    def import_spelling(lesson, entry, text)
      meanings = {"en" => entry["meaning"], "ru" => entry["meaning_ru"]}.compact_blank
      source = "Textbook #{lesson.label}"
      audio = lesson.audio_url(entry)
      pinyin = settled_pinyin(entry)
      spoken = pinyin&.gsub(ASIDE, " ")&.squish

      if entry["category"] == "Ph"
        lexeme = @upserter.phrase(text, meanings:, audio_url: audio, source:)
        @phrase_texts << lexeme.text
        @upserter.link(lexeme, characters_of(text, source))
      else
        lexeme = @upserter.word(
          text,
          readings: {"pinyin" => pinyin, "zhuyin" => Huayu::Zhuyin.from_pinyin(spoken)}.compact_blank,
          meanings:,
          audio_url: audio,
          pos: entry["category"],
          source:
        )
        han = text.chars.grep(HAN)
        @upserter.link(lexeme, characters_of(text, source), readings: character_readings(han, spoken))
      end

      lexeme
    end

    def settled_pinyin(entry)
      reading = entry["pinyin"].to_s
      return reading.presence unless reading.include?("/")
      return nil if entry["traditional"].to_s.include?("/")

      reading.split("/").first.strip.presence
    end

    def characters_of(text, source)
      text.chars.grep(HAN).map do |char|
        @characters[char] ||= @upserter.character(char, source:)
      end
    end

    def character_readings(han_chars, pinyin)
      syllables = Huayu::Zhuyin.syllabify(pinyin)
      return [] if syllables.nil? || syllables.length != han_chars.length

      syllables.pluck("pinyin")
    end

    def aggregate_character_readings
      Lexeme.where(kind: :character).find_each do |character|
        next if character.reading_set.any?

        readings = character.parent_links.where.not(reading: [nil, ""]).group(:reading).count
        next if readings.empty?

        ordered = readings.sort_by { |reading, count| [-count, reading] }.map(&:first)
        character.readings = {"pinyin" => ordered.first, "zhuyin" => Huayu::Zhuyin.from_pinyin(ordered.first)}
        character.data = character.data.merge(
          "readings" => ordered.map { |pinyin| {"pinyin" => pinyin, "zhuyin" => Huayu::Zhuyin.from_pinyin(pinyin)} }
        )
        character.save!
      end
    end

    def link_phrases_to_words
      Huayu::TextAnalyzer.reset_vocabulary!
      analyzer = Huayu::TextAnalyzer.new
      entries = Lexeme.in_order_of(:kind, %i[measure_word collocation word]).index_by(&:text)
      characters = Lexeme.where(kind: :character).select(:id)

      Lexeme.where(kind: :phrase).where.not(id: Lexeme.practice_phrases.select(:id)).find_each do |phrase|
        LexemeLink.where(parent: phrase).where.not(child_id: characters).delete_all
        @upserter.link(phrase, analyzer.segment(phrase.text).filter_map { |token| entries[token] })
      end
    end

    def collection_for(lesson)
      Collection
        .curated
        .create_with(
          kind: :lesson,
          description: lesson.title_zh,
          level_tag: "Textbook B#{lesson.book}",
          position: (lesson.book * 100) + lesson.lesson
        )
        .find_or_create_by!(name: "Textbook #{lesson.label} · #{lesson.title_en}")
    end

    def stats
      {
        characters: Lexeme.where(kind: :character).count,
        words: Lexeme.where(kind: :word).count,
        phrases: Lexeme.where(kind: :phrase).count,
        links: LexemeLink.count,
        collections: Collection.count
      }
    end
  end
end
