# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CourseSegmentation do
  describe "the authored corrections" do
    before { Huayu::CourseLessons.reset! }

    let(:clauses) do
      Huayu::CourseLessons
        .lessons
        .flat_map(&:lines)
        .flat_map { |line|
          Huayu::CoursePersona.pieces(line.zh).grep(String).flat_map { |piece| piece.split(described_class::BREAK) }
        }
        .to_set
    end

    it "corrects the cuts that read a wrong word into a lesson line" do
      expect(described_class.cuts).to(
        include(
          "新聞說明天不用上班" => %w[新聞 說 明天 不用 上班],
          "你是哪國人" => %w[你 是 哪 國 人],
          "課程已於上月通過" => %w[課程 已 於 上月 通過]
        )
      )
    end

    it "keys every correction by a whole clause of a course line, and its tokens spell that clause" do
      offenders = described_class.cuts.filter_map do |clause, tokens|
        problems = []
        problems << "not a clause of the course" unless clauses.include?(clause)
        problems << "tokens spell #{tokens.join}" unless tokens.join == clause
        problems << "has an empty token" if tokens.any?(&:blank?)
        "#{clause}: #{problems.join(", ")}" if problems.any?
      end

      expect(offenders).to(be_empty)
    end
  end

  describe "the lesson text" do
    let(:cuts) { {"新聞說明天不用上班" => %w[新聞 說 明天 不用 上班]} }
    let(:line) { Struct.new(:zh).new("{name}，新聞說明天不用上班！") }

    before { allow(described_class).to(receive(:cuts).and_return(cuts)) }

    it "uses the authored cut for a corrected clause and keeps the persona slot and the punctuation as they were" do
      tokens = Huayu::CourseText.new(analyzer: Huayu::TextAnalyzer.new(locale: :en)).tokens([line]).first

      expect(tokens.first).to(be_a(Huayu::CoursePersona::Slot))
      expect(tokens.drop(1).map(&:text)).to(eq(%w[， 新聞 說 明天 不用 上班 ！]))
    end

    it "leaves a line without a corrected clause to the analyzer" do
      expect(described_class.parts("你好，我是學生。")).to(eq(["你好，我是學生。"]))
      expect(described_class.parts("好，新聞說明天不用上班！")).to(
        eq(["好，", %w[新聞 說 明天 不用 上班], "！"])
      )
    end
  end
end
