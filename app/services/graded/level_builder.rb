# frozen_string_literal: true

module Graded
  class LevelBuilder
    TBCL = "huayu/school_levels.json"
    IDS = %w[novice1 novice2 a1 a2 b1 b2 c].freeze
    HAN = /\A\p{Han}+\z/

    def initialize(target: AppData.path(Levels::PATH), tocfl: Huayu::TocflImporter.new)
      @target = Pathname(target)
      @tocfl = tocfl
    end

    def call
      official = @tocfl.words
      placed = tbcl_words.merge(official)
      levels = SentenceProfile::TOCFL_LEVELS.each_with_index.map { |tag, index|
        listed = official.select { |_word, at| at <= index }.keys
        {id: IDS[index], tag:, words: listed.size, chars: listed.join.chars.uniq.size}
      }
      words = levels.each_index.map { |index| placed.select { |_word, at| at == index }.keys.sort }
      @target.write("#{JSON.pretty_generate(levels:, words:)}\n")
      Levels.reset!
      levels
    end

    private

    def tbcl_words
      JSON.parse(AppData.path(TBCL).read).each_with_object({}) do |row, all|
        grade = row["level"][/\d+/].to_i
        next if grade.zero?

        index = Lexemes::LevelScale::TBCL_TO_TOCFL.fetch(grade) - 1
        row["traditional"].split("/").each do |form|
          word = form.sub(/[\d()（）].*/, "").strip
          all[word] = [all[word], index].compact.min if word.match?(HAN)
        end
      end
    end
  end
end
