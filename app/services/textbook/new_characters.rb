# frozen_string_literal: true

module Textbook
  class NewCharacters
    WORDS = 4
    LONGEST_WORD = 4
    LOOKALIKES = 4
    MET = 8
    HAN = /\A\p{Han}\z/

    LESSON_CHARS_SQL = <<~SQL
      SELECT c.ch, (t.book, t.lesson) = (:book, :lesson) AS current, e.n * 1000 + c.k AS position
      FROM textbook_lessons t
      CROSS JOIN LATERAL jsonb_array_elements(t.vocabulary) WITH ORDINALITY AS e(entry, n)
      CROSS JOIN LATERAL regexp_split_to_table(e.entry ->> 'traditional', '') WITH ORDINALITY AS c(ch, k)
      WHERE (t.book, t.lesson) <= (:book, :lesson)
    SQL
      .squish

    NEW_SQL = <<~SQL
      SELECT ch FROM (#{LESSON_CHARS_SQL}) chars GROUP BY ch HAVING bool_and(current) ORDER BY min(position)
    SQL
      .squish

    MET_SQL = <<~SQL
      lexemes.text IN (SELECT ch FROM (#{LESSON_CHARS_SQL}) chars WHERE NOT current)
      AND lexemes.data ->> 'radical' IN (:radicals)
    SQL
      .squish

    WORDS_SQL = <<~SQL
      SELECT ranked.* FROM (
        SELECT lexemes.*, links.child_id AS character_id,
          row_number() OVER (
            PARTITION BY links.child_id
            ORDER BY
              CASE WHEN lexemes.data ? 'tocfl_level' THEN lexemes.level_index END NULLS LAST,
              lexemes.freq_rank NULLS LAST,
              char_length(lexemes.text),
              lexemes.text
          ) AS place
        FROM (SELECT DISTINCT child_id, parent_id FROM lexeme_links WHERE child_id IN (:ids)) links
        JOIN lexemes ON lexemes.id = links.parent_id
        WHERE lexemes.kind = :kind AND lexemes.text NOT IN (:skip) AND char_length(lexemes.text) <= :longest
      ) ranked
      WHERE place <= :limit
    SQL
      .squish

    Card = Data.define(:lexeme, :token, :lesson_words, :words, :lookalikes, :strokes) do
      def text = lexeme.text

      def radical = lexeme.data["radical"].presence

      def difficulty = lexeme.data["difficulty"]

      def strokes? = strokes
    end

    Family = Data.define(:radical, :cards, :met)

    def initialize(lesson, vocabulary:)
      @lesson = lesson
      @vocabulary = vocabulary
    end

    def cards
      @cards ||= begin
        lexemes = new_texts.filter_map { |text| @vocabulary.characters[text] }
        words = dictionary_words(lexemes)
        lexemes.map do |lexeme|
          Card.new(
            lexeme:,
            token: token(lexeme.text, lexeme),
            lesson_words: @vocabulary
              .items
              .select { |item| item.token && item.text.include?(lexeme.text) }
              .map(&:token),
            words: words.fetch(lexeme.id, []).map { |word| token(word.text, word) },
            lookalikes: Huayu::ConfusableCharacters.for(lexeme.text, limit: LOOKALIKES).map { |text|
              token(text, extra_characters[text])
            },
            strokes: Huayu::StrokeData.has?(lexeme.text)
          )
        end
      end
    end

    def by_difficulty
      cards.each_with_index.sort_by { |card, index| [card.difficulty || Float::INFINITY, index] }.map(&:first)
    end

    def by_radical
      met = met_by_radical
      cards.group_by(&:radical).map do |radical, members|
        Family.new(
          radical:,
          cards: members,
          met: met.fetch(radical, []).first(MET).map { |lexeme| token(lexeme.text, lexeme) }
        )
      end
    end

    def tokens
      cards.flat_map { |card| [card.token, *card.lesson_words, *card.words, *card.lookalikes] } +
        by_radical.flat_map(&:met)
    end

    private

    def bounds = {book: @lesson.book, lesson: @lesson.lesson}

    def new_texts
      @new_texts ||= Lexeme
        .connection
        .select_values(Lexeme.sanitize_sql_array([NEW_SQL, bounds]))
        .grep(HAN)
    end

    def met_by_radical
      return @met_by_radical if defined?(@met_by_radical)

      radicals = cards.filter_map(&:radical).uniq
      @met_by_radical = if radicals.empty?
        {}
      else
        Lexeme
          .where(kind: :character)
          .where(MET_SQL, **bounds, radicals:)
          .order(:freq_rank, :text)
          .group_by { |lexeme| lexeme.data["radical"] }
      end
    end

    def dictionary_words(lexemes)
      return {} if lexemes.empty?

      skip = @vocabulary.items.map(&:text).presence || [""]
      Lexeme
        .find_by_sql(
          [
            WORDS_SQL,
            {ids: lexemes.map(&:id), kind: Lexeme.kinds.fetch("word"), skip:, limit: WORDS, longest: LONGEST_WORD}
          ]
        )
        .group_by { |word| word["character_id"] }
    end

    def extra_characters
      @extra_characters ||= begin
        texts = new_texts.flat_map { |text| Huayu::ConfusableCharacters.for(text, limit: LOOKALIKES) }.uniq
        texts.empty? ? {} : Lexeme.where(kind: :character, text: texts).index_by(&:text)
      end
    end

    def token(text, lexeme)
      Huayu::TextAnalyzer::Token.new(
        kind: text.length > 1 ? :word : :char,
        text:,
        lexeme:,
        chars: text.chars.filter_map { |char| @vocabulary.characters[char] || extra_characters[char] }
      )
    end
  end
end
