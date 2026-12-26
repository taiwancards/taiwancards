# frozen_string_literal: true

module Offline
  class Pages
    include Rails.application.routes.url_helpers

    Result = Data.define(:paths, :entries)

    Entry = Data.define(:text, :zhuyin, :pinyin, :en, :ru, :vi, :de, :ind, :ja, :path, :kind) do
      def to_row
        [
          text,
          zhuyin,
          pinyin,
          en,
          ru,
          path,
          kind,
          *[vi, de, ind, ja].map { |gloss| gloss == en ? "" : gloss }
        ]
      end
    end

    CORE_PATHS = %w[
      /offline
      /offline/browse
      /hanzi
      /copybook
      /syllables
      /variants
      /metro
      /names
      /tones
      /cangjie
    ].freeze

    TAIWAN_PATHS = %w[/everyday /phrases /notices /calendar /medicine /culture /games /metro].freeze

    SENTENCE_LIMIT = 8_000

    def initialize(section)
      @section = section
    end

    def call
      return level if section.leveled?

      case section.id
      when "core"
        core
      when "grammar"
        grammar
      when "graded"
        graded
      when "cangjie"
        cangjie
      when "taiwan"
        taiwan
      when "reference"
        reference
      when "chengyu"
        chengyu
      else
        Result.new(paths: [], entries: [])
      end
    end

    private

    attr_reader :section

    def core = Result.new(paths: CORE_PATHS, entries: [])

    def grammar
      lessons = Huayu::GrammarLessons.all
      pairs = Huayu::WordPairs.lessons
      Result.new(
        paths: [
          grammar_path,
          *lessons.map { |lesson| grammar_lesson_path(id: lesson.to_param) },
          word_pairs_path,
          *pairs.map { |pair| word_pair_path(id: pair.to_param) }
        ],
        entries: lessons.map { |lesson| lesson_entry(lesson) } + pairs.map { |pair| pair_entry(pair) }
      )
    end

    def pair_entry(pair)
      Entry.new(
        text: pair.title,
        zhuyin: "",
        pinyin: "",
        en: pair.gist(:en).to_s,
        ru: pair.gist(:ru).to_s,
        vi: pair.gist(:vi).to_s,
        de: pair.gist(:de).to_s,
        ind: pair.gist(:id).to_s,
        ja: HanScript.plain(pair.gist(:ja)),
        path: word_pair_path(id: pair.to_param),
        kind: "grammar"
      )
    end

    def lesson_entry(lesson)
      Entry.new(
        text: lesson.head.to_s,
        zhuyin: "",
        pinyin: "",
        en: lesson.title(:en).to_s,
        ru: lesson.title(:ru).to_s,
        vi: lesson.title(:vi).to_s,
        de: lesson.title(:de).to_s,
        ind: lesson.title(:id).to_s,
        ja: HanScript.plain(lesson.title(:ja)),
        path: grammar_lesson_path(id: lesson.to_param),
        kind: "grammar"
      )
    end

    def graded
      texts = Graded::Library.all
      Result.new(
        paths: [
          graded_path,
          *Graded::Library.groups.map { |group| graded_level_path(level: group) },
          *texts.map { |text| graded_text_path(level: text.group, id: text.id) }
        ],
        entries: texts.map { |text| graded_entry(text) }
      )
    end

    def graded_entry(text)
      Entry.new(
        text: text.zh.to_s,
        zhuyin: "",
        pinyin: "",
        en: text.title(:en).to_s,
        ru: text.title(:ru).to_s,
        vi: text.title(:vi).to_s,
        de: text.title(:de).to_s,
        ind: text.title(:id).to_s,
        ja: HanScript.plain(text.title(:ja)),
        path: graded_text_path(level: text.group, id: text.id),
        kind: "text"
      )
    end

    def cangjie
      lessons = Huayu::CangjieLessons.all
      Result.new(
        paths: [cangjie_path, cangjie_lessons_path, *lessons.map { |lesson| cangjie_lesson_path(id: lesson.to_param) }],
        entries: lessons.map { |lesson| cangjie_entry(lesson) }
      )
    end

    def cangjie_entry(lesson)
      Entry.new(
        text: lesson.letter.to_s,
        zhuyin: "",
        pinyin: lesson.key.to_s,
        en: lesson.title_for(:en).to_s,
        ru: lesson.title_for(:ru).to_s,
        vi: lesson.title_for(:vi).to_s,
        de: lesson.title_for(:de).to_s,
        ind: lesson.title_for(:id).to_s,
        ja: HanScript.plain(lesson.title_for(:ja)),
        path: cangjie_lesson_path(id: lesson.to_param),
        kind: "text"
      )
    end

    def taiwan
      notices = Huayu::TaiwanNotices.situations.map { |situation| notices_situation_path(situation: situation) }
      Result.new(paths: TAIWAN_PATHS + notices, entries: [])
    end

    def reference
      lexemes = Lexeme.where(kind: %i[radical measure_word particle]).to_a
      Result.new(
        paths: [
          radicals_path,
          liangci_path,
          zhuci_path,
          tocfl_levels_path,
          tbcl_levels_path,
          *lexemes.map { |lexeme| lexeme_path_for(lexeme) }
        ],
        entries: lexemes.map { |lexeme| lexeme_entry(lexeme) }
      )
    end

    def chengyu
      lexemes = Lexeme
        .where(kind: Lexeme::DICTIONARY_KINDS)
        .visible_to(nil)
        .where("lexemes.data ->> 'chengyu' = 'true'")
        .to_a

      Result.new(
        paths: lexemes.map { |lexeme| lexeme_path_for(lexeme) },
        entries: lexemes.map { |lexeme| lexeme_entry(lexeme) }
      )
    end

    def level
      words = level_words
      characters = level_characters(words)
      sentences = level_sentences
      lexemes = words + characters

      Result.new(
        paths: [
          *lexemes.map { |lexeme| lexeme_path_for(lexeme) },
          *sentences.map { |row| sentence_path(id: row.to_param) }
        ],
        entries: [*lexemes.map { |lexeme| lexeme_entry(lexeme) }, *sentences.map { |row| sentence_entry(row) }]
      )
    end

    def level_words
      collection = Collection.curated.find_by(kind: :tocfl, level_tag: section.level)
      return [] if collection.nil?

      Lexeme.visible_to(nil).where(id: collection.collection_items.select(:lexeme_id)).to_a
    end

    def level_characters(words)
      return [] if words.empty?

      ids = LexemeLink.where(parent_id: words.map(&:id)).distinct.pluck(:child_id)
      Lexeme.visible_to(nil).where(kind: %i[character radical], id: ids).to_a
    end

    def level_sentences
      position = SentenceProfile::TOCFL_LEVELS.index(section.level)
      return [] if position.nil?

      Lexeme
        .visible_to(nil)
        .where(kind: :sentence)
        .where(id: SentenceProfile.where(tocfl_exact: true, tocfl_index: position + 1).select(:lexeme_id))
        .order(:score, :id)
        .limit(SENTENCE_LIMIT)
        .to_a
    end

    def lexeme_path_for(lexeme)
      case lexeme.kind.to_s
      when "character"
        character_path(text: lexeme.text)
      when "radical"
        radical_path(text: lexeme.text)
      when "sentence"
        sentence_path(id: lexeme.to_param)
      when "measure_word"
        liangci_entry_path(text: lexeme.text)
      when "particle"
        zhuci_entry_path(text: lexeme.text)
      else
        dict_entry_path(text: lexeme.text)
      end
    end

    def lexeme_entry(lexeme)
      reading = lexeme.readings.is_a?(Hash) ? lexeme.spoken : {}

      Entry.new(
        text: lexeme.text,
        zhuyin: reading["zhuyin"].to_s,
        pinyin: reading["pinyin"].to_s,
        en: lexeme.meanings["en"].to_s,
        ru: lexeme.meanings["ru"].to_s,
        vi: lexeme.meanings["vi"].to_s,
        de: lexeme.meanings["de"].to_s,
        ind: lexeme.meanings["ind"].to_s,
        ja: lexeme.meanings["ja"].to_s,
        path: lexeme_path_for(lexeme),
        kind: lexeme.kind.to_s
      )
    end

    def sentence_entry(lexeme)
      Entry.new(
        text: lexeme.text,
        zhuyin: "",
        pinyin: "",
        en: lexeme.meanings["en"].to_s,
        ru: lexeme.meanings["ru"].to_s,
        vi: lexeme.meanings["vi"].to_s,
        de: lexeme.meanings["de"].to_s,
        ind: lexeme.meanings["ind"].to_s,
        ja: lexeme.meanings["ja"].to_s,
        path: sentence_path(id: lexeme.to_param),
        kind: "sentence"
      )
    end
  end
end
