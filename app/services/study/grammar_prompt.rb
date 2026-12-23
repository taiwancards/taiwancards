# frozen_string_literal: true

module Study
  class GrammarPrompt
    BLANK = "＿"

    attr_reader :example, :head

    def initialize(lesson, turn: 0, blanks: nil)
      @head = lesson&.head.to_s
      @blanks = Array(blanks)
      examples = lesson&.examples.to_a
      @example = examples[turn % examples.size] if examples.any?
    end

    def sentence = example&.zh.to_s

    def blanked? = @blanks.include?(sentence) && @head.present? && sentence.scan(@head).one?

    def question = "#{before}#{BLANK * @head.length}#{after}"

    def before = sentence.partition(@head).first

    def after = sentence.partition(@head).last
  end
end
