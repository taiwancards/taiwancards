# frozen_string_literal: true

module Graded
  class Shelf
    Progress = Data.define(:read, :total) do
      def started? = read.positive?

      def finished? = total.positive? && read == total

      def percent = total.zero? ? 0 : (100.0 * read / total).round
    end

    def initialize(user)
      @user = user
    end

    def read?(text) = completions.key?(text.id)

    def completion(text) = completions[text.id]

    def progress(group)
      texts = Library.texts(group)
      Progress.new(read: texts.count { |text| read?(text) }, total: texts.size)
    end

    def overall
      parts = Library.levels.map { |level| progress(level) }
      Progress.new(read: parts.sum(&:read), total: parts.sum(&:total))
    end

    def known_percent(text)
      words = text.words
      words.empty? ? 0 : (100.0 * words.count { |word| known_words.include?(word) } / words.size).round
    end

    def level
      @level ||= begin
        levels = Library.levels.map { |id| Levels.find(id) }
        stated = levels.rfind { |level| level.index < stated_index }
        remembered = levels.rfind { |level| level.words <= known_total }
        [stated, remembered].compact.max_by(&:index) || levels.first
      end
    end

    def next_text
      return nil if level.nil?

      @next_text ||= begin
        ids = Library.levels
        ids.drop(ids.index(level.id)).flat_map { |id| Library.texts(id) }.find { |text| !read?(text) }
      end
    end

    private

    def stated_index
      grade = @user.level_grade.clamp(0, Lexemes::LevelScale::TBCL_TO_TOCFL.size - 1)
      grade.zero? ? 0 : Lexemes::LevelScale::TBCL_TO_TOCFL.fetch(grade)
    end

    def completions
      @completions ||= GradedCompletion.owned_by(@user).index_by(&:text_id)
    end

    def known = LexemeMemory.owned_by(@user).state_review.where(facet: LexemeMemory.facets[:recognition]).joins(:lexeme)

    def known_total = known.where(lexemes: {kind: :word}).count

    def known_words
      @known_words ||= known
        .where(lexemes: {text: Library.all.flat_map(&:words).uniq})
        .distinct
        .pluck("lexemes.text")
        .to_set
    end
  end
end
