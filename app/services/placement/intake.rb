# frozen_string_literal: true

module Placement
  class Intake
    QUESTIONS = {
      "experience" => %w[none some year more],
      "script" => %w[none pinyin zhuyin both],
      "characters" => %w[none few read write],
      "variety" => %w[none unsure china taiwan]
    }.freeze

    EXPERIENCE_PRIOR = {"none" => 0, "some" => 1, "year" => 3, "more" => 5}.freeze
    CHARACTER_PRIOR = {"few" => 2, "read" => 4, "write" => 5}.freeze

    HEARING_AXES = %w[listening listening_sentences].freeze
    READING_AXES = %w[lexis characters sentences grammar replies].freeze

    Result = Data.define(:answers, :prior, :axes, :script) do
      def axis?(name) = axes.include?(name.to_s)

      def reads? = answers["characters"] != "none"

      def simplified? = answers["variety"] == "china"

      def from_zero? = answers["experience"] == "none" && answers["characters"] == "none"
    end

    def self.call(...) = new.call(...)

    def self.complete?(answers)
      QUESTIONS.all? { |name, allowed| allowed.include?(answers.to_h[name].to_s) }
    end

    def call(answers)
      answers = sanitize(answers)

      Result.new(answers:, prior: prior_for(answers), axes: axes_for(answers), script: script_for(answers))
    end

    private

    def sanitize(answers)
      QUESTIONS.to_h do |name, allowed|
        value = answers.is_a?(Hash) ? (answers[name] || answers[name.to_sym]).to_s : ""
        [name, allowed.include?(value) ? value : allowed.first]
      end
    end

    def prior_for(answers)
      heard = EXPERIENCE_PRIOR.fetch(answers["experience"])
      read = CHARACTER_PRIOR[answers["characters"]]
      read ? [heard, read].min : heard
    end

    def axes_for(answers)
      axes = HEARING_AXES.dup
      axes << "tones" unless answers["experience"] == "none"
      axes << "syllables" if answers["script"] != "none"
      return axes if answers["characters"] == "none"

      axes.concat(READING_AXES)
      axes << "script" if script_for(answers) == "zhuyin"
      axes << "taiwan"
      axes << "traditional" if answers["variety"] == "china"
      axes
    end

    def script_for(answers)
      case answers["script"]
      when "zhuyin", "both"
        "zhuyin"
      when "pinyin"
        "pinyin"
      else
        "none"
      end
    end
  end
end
