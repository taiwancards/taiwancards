# frozen_string_literal: true

module Graded
  class Audit
    LINES = 8

    Report = Data.define(:text, :level, :new_share, :issues) do
      def clean? = issues.empty?

      def to_s = format("%-8s %-8s %4.1f%% new  %s", level, text, new_share * 100, issues.join("; "))
    end

    def initialize(guard: Huayu::ChinaGuard.new)
      @guard = guard
    end

    def call = Library.all.map { |text| inspect_text(text) }

    private

    def inspect_text(text)
      fit = text.fit
      level = Levels.find(text.level)
      Report.new(text: text.id, level: level.id, new_share: fit.new_share(level), issues: faults(text, fit, level))
    end

    def faults(text, fit, level)
      issues = []
      issues << "belongs to #{fit.level&.id || "no level"}" unless fit.level == level
      issues << "words do not match the lines" if text.lines.any? { |line|
        line.zh.exclude?(line.words.first.to_s) || line.words.empty?
      }
      unnoted = fit.outside(level).reject { |word| noted?(text, word) }
      issues << "no note for #{unnoted.join(" ")}" if unnoted.any?
      issues << "#{text.sentences} lines" if text.sentences < LINES
      issues << "missing title" if Locales::STORED.any? { |key| text.titles[key].blank? }
      issues.concat(translations(text))
      issues.concat(script(text))
      issues.concat(grammar(text))
    end

    def noted?(text, word) = text.notes.any? { |note| note.zh.include?(word) || word.include?(note.zh) }

    def grammar(text)
      unknown = text.lines.flat_map(&:grammar).uniq.reject { |slug| Huayu::GrammarLessons.find(slug)&.slug == slug }
      unknown.any? ? ["unknown grammar #{unknown.join(" ")}"] : []
    end

    def translations(text)
      missing = [*text.lines, *text.notes].reject { |entry| Locales::STORED.all? { |key| entry.names[key].present? } }
      missing.any? ? ["#{missing.size} lines or notes without a translation"] : []
    end

    def script(text)
      offender = @guard.offender(text.body)
      strays = Huayu::SimpToTrad.available? ? simplified(text.body) : []
      [("China wording #{offender}" if offender), ("simplified #{strays.join(" ")}" if strays.any?)].compact
    end

    def simplified(body)
      table = Huayu::SimpToTrad.table
      body.each_char.select { |char| table[char].present? && table[char] != char && traditional.exclude?(char) }.uniq
    end

    def traditional = @traditional ||= Levels.characters
  end
end
