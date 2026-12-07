# frozen_string_literal: true

require "rails_helper"

RSpec.describe Placement::Plan do
  def intake(answers) = Placement::Intake.call(answers)

  def rows(axis, grade, correct, count, stage: 2)
    Array.new(count) { {"axis" => axis, "grade" => grade, "guess" => 0.25, "correct" => correct, "stage" => stage} }
  end

  def opening(*answers)
    answers.each_with_index.map do |(axis, grade, correct), _index|
      {"axis" => axis, "grade" => grade, "guess" => 0.25, "correct" => correct, "stage" => 1}
    end
  end

  let(:listener) { {"experience" => "some", "script" => "pinyin", "characters" => "none", "variety" => "unsure"} }
  let(:reader) { {"experience" => "year", "script" => "zhuyin", "characters" => "read", "variety" => "taiwan"} }

  describe "the quick first stage" do
    it "starts the staircase at the grade the learner gave and alternates word and recording" do
      first = described_class.new(intake(reader), []).next_step
      second = described_class.new(intake(reader), opening(["lexis", 3, true])).next_step

      expect([first.axis, first.grade]).to(eq(["lexis", 3]))
      expect(second.axis).to(eq("listening"))
    end

    it "climbs two grades after a right answer and falls two after a wrong one until the first turn" do
      up = described_class.new(intake(reader), opening(["lexis", 3, true])).next_step
      down = described_class.new(intake(reader), opening(["lexis", 3, false])).next_step

      expect(up.grade).to(eq(5))
      expect(down.grade).to(eq(1))
    end

    it "moves by one grade once the answers have turned" do
      asked = opening(["lexis", 3, true], ["listening", 5, false])

      expect(described_class.new(intake(reader), asked).next_step.grade).to(eq(4))
    end

    it "climbs over the whole range whatever the learner said" do
      asked = opening(["lexis", 1, true], ["listening", 3, true], ["lexis", 5, true])
      step = described_class.new(intake(reader.merge("experience" => "none")), asked).next_step

      expect(step.grade).to(eq(7))
    end

    it "plays only recordings to a learner who reads no characters" do
      first = described_class.new(intake(listener), []).next_step
      second = described_class.new(intake(listener), opening(["listening", 1, true])).next_step

      expect([first.axis, second.axis]).to(eq(%w[listening listening_sentences]))
    end

    it "hands over to the provisional result after eight questions" do
      asked = opening(*Array.new(described_class::STAGE_ONE) { ["lexis", 3, true] })

      expect(described_class.new(intake(reader), asked).next_step.action).to(eq(:estimate))
    end

    it "falls back to the other kind when one cannot be built" do
      step = described_class.new(intake(reader), []).next_step(skip: ["lexis"])

      expect(step.axis).to(eq("listening"))
    end

    it "calls a learner at chance on the easiest items a complete beginner" do
      asked = opening(*Array.new(8) { |index| ["listening", 1, index.zero?] })

      expect(described_class.new(intake(reader), asked)).to(be_beginner)
    end

    it "does not call someone who knows the easiest items a beginner" do
      asked = opening(*Array.new(8) { |index| ["listening", 1, index < 6] })

      expect(described_class.new(intake(reader), asked)).not_to(be_beginner)
    end
  end

  describe "the refining stage" do
    def refine(answers, asked, **) = described_class.new(intake(answers), asked, stage: 2, **)

    it "starts every axis from the quick estimate rather than from the self-report" do
      asked = opening(*Array.new(8) { |index| [index.even? ? "lexis" : "listening", 6, true] })

      step = refine(reader.merge("experience" => "some"), asked).next_step

      expect(step.axis).to(eq("listening_sentences"))
      expect(step.grade).to(be >= 6)
    end

    it "gives every open axis its minimum before stopping" do
      asked = rows("listening", 3, true, 4) + rows("listening_sentences", 3, true, 3)
      newcomer = listener.merge("experience" => "none", "script" => "none")

      expect(refine(newcomer, asked).next_step.axis).to(eq("listening_sentences"))
    end

    it "stops early once every axis has its minimum and the estimate is steady" do
      asked = rows("listening", 3, true, 8) +
        rows("listening", 4, false, 8) +
        rows("listening_sentences", 3, true, 8) +
        rows("listening_sentences", 4, false, 8) +
        rows("tones", 3, true, 2) +
        rows("syllables", 3, true, 2)

      expect(refine(listener, asked).next_step.action).to(eq(:finish))
    end

    it "keeps asking while the estimate is still loose" do
      asked = rows("listening", 3, true, 2) +
        rows("listening", 5, false, 2) +
        rows("listening_sentences", 4, true, 2) +
        rows("listening_sentences", 4, false, 2) +
        rows("tones", 3, true, 2) +
        rows("syllables", 3, true, 2)

      expect(refine(listener, asked).next_step.action).to(eq(:ask))
    end

    it "never goes beyond the total question limit" do
      asked = rows("lexis", 3, true, described_class::MAX_TOTAL)

      expect(refine(reader, asked).next_step.action).to(eq(:finish))
    end

    it "serves near the estimate and probes one grade above on alternate items" do
      asked = rows("grammar", 4, true, 2) + rows("grammar", 5, false, 2)
      theta = Placement::Ability
        .call(asked, center: Placement::Ability.call([]).theta, sigma: described_class::AXIS_SIGMA)
        .theta
      others = intake(reader).axes - ["grammar"]

      even = refine(reader, asked).next_step(skip: others)
      odd = refine(reader, asked + rows("grammar", 4, true, 1)).next_step(skip: others)

      expect(even.grade).to(eq(theta.round))
      expect(odd.grade).to(be > even.grade - 1)
    end

    it "keeps replies within the five course stages and closes them at the ceiling" do
      others = intake(reader).axes - ["replies"]
      climbing = refine(reader, rows("replies", 5, true, 1)).next_step(skip: others)
      topped = refine(reader, rows("replies", 5, true, 2)).next_step(skip: others)

      expect(climbing.grade).to(eq(5))
      expect(topped.action).to(eq(:finish))
    end

    it "closes an axis missed twice at its easiest grade" do
      others = intake(reader).axes - ["characters"]

      expect(refine(reader, rows("characters", 1, false, 2)).next_step(skip: others).action).to(eq(:finish))
    end

    it "leaves out an axis the item bank ran out of" do
      expect(refine(listener, [], closed: ["listening"]).next_step.axis).not_to(eq("listening"))
    end
  end

  describe "the outcome" do
    it "reports each measured skill and hides one with fewer than three answers" do
      asked = rows("listening", 6, true, 4) + rows("characters", 1, false, 4) + rows("grammar", 3, true, 2)

      skills = described_class.new(intake(reader), asked, stage: 2).outcome["skills"]

      expect(skills.keys).to(contain_exactly("listening", "characters"))
      expect(skills["listening"]["grade"]).to(be > skills["characters"]["grade"])
    end

    it "keeps a cautious reading side and listening side for seeding" do
      asked = rows("listening", 6, true, 4) +
        rows("listening", 7, false, 2) +
        rows("lexis", 2, true, 4) +
        rows("lexis", 3, false, 2)

      sides = described_class.new(intake(reader), asked, stage: 2).outcome["sides"]

      expect(sides["listening"]).to(be > sides["reading"])
    end

    it "scores the diagnostics as a share of right answers" do
      asked = rows("script", 2, true, 1) + rows("script", 2, false, 2)

      expect(described_class.new(intake(reader), asked, stage: 2).outcome["diagnostics"]["script"]).to(
        be_within(0.01).of(1 / 3.0)
      )
    end

    it "counts the questions still owed for the progress line" do
      position, total = described_class.new(intake(listener), rows("listening", 3, true, 8), stage: 2).progress

      expect(position).to(eq(9))
      expect(total).to(be > position)
    end
  end
end
