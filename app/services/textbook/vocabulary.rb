# frozen_string_literal: true

module Textbook
  class Vocabulary
    LIST = /-([IVX]+)-\d+\z/
    ROMAN = %w[I II III IV V VI VII VIII IX X].freeze
    KINDS = %i[word phrase collocation character].freeze
    HAN = /\p{Han}/
    PHRASE = "Ph"
    NAME = ""
    ASIDE = /[（(][^）)]*[）)]/

    Item = Data.define(:entry, :text, :lexeme, :token, :note, :example) do
      def category = entry["category"].to_s

      def name? = category == NAME

      def phrase? = category == PHRASE
    end

    List = Data.define(:number, :text, :items) do
      def words = items.reject { |item| item.name? || item.phrase? }

      def names = items.select(&:name?)

      def phrases = items.select(&:phrase?)
    end

    def initialize(lesson, content: LessonContent.new(lesson.content))
      @lesson = lesson
      @content = content
    end

    def lists
      @lists ||= items.group_by { |item| item.entry["name"].to_s[LIST, 1] }.map do |roman, members|
        number = ROMAN.index(roman).to_i + 1
        List.new(number:, text: @content.texts[number - 1], items: members)
      end
    end

    def items
      @items ||= @lesson.vocabulary.map do |entry|
        text = entry["traditional"].presence || entry["word"].to_s
        lexeme = spellings_of(entry).filter_map { |spelling| lexemes[spelling] }.first
        note = note_for(entry)
        Item.new(entry:, text:, lexeme:, token: token(text, lexeme), note:, example: example_for(entry, note))
      end
    end

    def lexeme_ids
      @lesson
        .vocabulary
        .flat_map { |entry| spellings_of(entry).filter_map { |spelling| lexemes[spelling]&.id } }
        .uniq
    end

    def characters
      @characters ||= Lexeme
        .where(
          kind: :character,
          text: @lesson.vocabulary.flat_map { |entry| entry["traditional"].to_s.scan(HAN) }.uniq
        )
        .index_by(&:text)
    end

    private

    def lexemes
      @lexemes ||= Lexeme
        .where(kind: KINDS)
        .index_by_spelling(@lesson.vocabulary.flat_map { |entry| spellings_of(entry) }, preference: KINDS)
    end

    def spellings_of(entry) = Spellings.of(entry["traditional"].presence || entry["word"])

    def token(text, lexeme)
      return if lexeme.nil?

      Huayu::TextAnalyzer::Token.new(
        kind: text.length > 1 ? :word : :char,
        text:,
        lexeme:,
        chars: text.scan(HAN).filter_map { |char| characters[char] }
      )
    end

    def note_for(entry)
      spellings = spellings_of(entry) + [entry["traditional"]]
      @content.vocabulary_notes.find { |note| spellings.include?(note.zh) }
    end

    def example_for(entry, note)
      spellings = spellings_of(entry).map { |spelling| spelling.gsub(ASIDE, "") }.compact_blank
      line = @content.text_lines.find { |candidate| spellings.any? { |spelling| candidate.zh.include?(spelling) } }
      line unless note&.examples&.any? { |example| example.zh.strip == line&.zh&.strip }
    end
  end
end
