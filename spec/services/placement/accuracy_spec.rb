# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Placement accuracy on simulated learners" do
  RUNS = 40
  KNOWS = 0.9
  ADMITS = 0.3

  READERS = {
    0 => {"experience" => "none", "script" => "zhuyin", "characters" => "few", "variety" => "taiwan"},
    1 => {"experience" => "some", "script" => "zhuyin", "characters" => "few", "variety" => "taiwan"},
    2 => {"experience" => "year", "script" => "zhuyin", "characters" => "few", "variety" => "taiwan"},
    3 => {"experience" => "year", "script" => "zhuyin", "characters" => "read", "variety" => "taiwan"},
    4 => {"experience" => "more", "script" => "zhuyin", "characters" => "read", "variety" => "china"},
    5 => {"experience" => "more", "script" => "zhuyin", "characters" => "write", "variety" => "taiwan"}
  }.freeze

  LISTENERS = {
    0 => {"experience" => "none", "script" => "none", "characters" => "none", "variety" => "none"},
    1 => {"experience" => "some", "script" => "pinyin", "characters" => "none", "variety" => "unsure"},
    3 => {"experience" => "year", "script" => "pinyin", "characters" => "none", "variety" => "taiwan"},
    5 => {"experience" => "more", "script" => "none", "characters" => "none", "variety" => "taiwan"}
  }.freeze

  def fake_bank
    serial = 0
    double("bank").tap do |bank|
      allow(bank).to(receive(:item_for)) do |axis:, grade:, **|
        serial += 1
        choices = axis == "taiwan" ? 2 : 4
        {
          "id" => "#{axis}-#{serial}",
          "axis" => axis,
          "grade" => grade.clamp(Placement::Plan.grades_for(axis)),
          "guess" => 1.0 / choices,
          "choices" => Array.new(choices, &:to_s),
          "answer" => 0
        }
      end
    end
  end

  def respond(item, grade, rng)
    return "0" if item["grade"] <= grade && rng.rand < KNOWS
    return PlacementTest::UNKNOWN if rng.rand < ADMITS

    rng.rand(item["choices"].length).to_s
  end

  def simulate(answers, grade, rng)
    bank = fake_bank
    test = PlacementTest.new(status: :in_progress, intake: {"answers" => answers})
    test.advance(bank)
    quick = nil

    Placement::Plan::MAX_TOTAL.next.times do
      if test.status_estimated?
        quick = test.profile["grade"]
        test.refine(bank)
      end

      break unless test.asking?

      test.answer(test.pending["id"], respond(test.pending, grade, rng))
      test.advance(bank)
    end

    {quick: quick || test.profile["grade"], full: test.profile["grade"], asked: test.answered_count}
  end

  def cells(intakes)
    rng = Random.new(20_261_205)
    intakes.flat_map do |prior, answers|
      (0..7).map { |grade| [prior, grade, Array.new(RUNS) { simulate(answers, grade, rng) }] }
    end
  end

  def within(results, grade, key) = results.count { |result| (result[key] - grade).abs <= 1 }.fdiv(results.length)

  def bias(results, grade) = results.sum { |result| result[:full] - grade }.fdiv(results.length)

  {"readers" => READERS, "learners who do not read characters" => LISTENERS}.each do |name, intakes|
    it "places #{name} within one grade from any self-report, reaching the beginner and top grades" do
      table = cells(intakes)

      table.each do |prior, grade, results|
        expect(within(results, grade, :full)).to(be >= 0.85, "full test, prior #{prior}, true grade #{grade}")
        expect(bias(results, grade).abs).to(be <= 0.5, "bias, prior #{prior}, true grade #{grade}")
        expect(within(results, grade, :quick)).to(be >= 0.7, "first stage, prior #{prior}, true grade #{grade}")
        expect(results.map { |result| result[:full] }).to(include(grade)) if [0, 6, 7].include?(grade)
        expect(results.map { |result| result[:asked] }.max).to(be <= Placement::Plan::MAX_TOTAL)
      end
    end
  end
end
