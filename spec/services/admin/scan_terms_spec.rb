# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::ScanTerms do
  let(:ann) { create(:user) }
  let(:bob) { create(:user) }

  def scan(user, terms, at: Time.current)
    travel_to(at) do
      Scan.create!(user:, day: Date.current, bytes: 1, width: 1, height: 1, state: :done, text: "x", terms:)
    end
  end

  def terms(words: {}, characters: {}, unknown: {}, runs: {})
    {"words" => words, "characters" => characters, "unknown" => unknown, "runs" => runs}
  end

  def found(text, count, example) = {text => {"count" => count, "example" => example}}

  before do
    scan(
      ann,
      terms(words: {"溫泉" => 2}, characters: {"湯" => 3}, runs: found("湯屋", 2, "溫泉湯屋")),
      at: 2.days.ago
    )
    scan(ann, terms(words: {"溫泉" => 1}, runs: found("湯屋", 1, "新湯屋開幕")), at: 1.day.ago)
    scan(
      bob,
      terms(words: {"旅館" => 1}, characters: {"湯" => 1}, unknown: found("㵘", 1, "請㵘")),
      at: 3.days.ago
    )
    scan(bob, terms(runs: found("湯屋", 1, "舊湯屋")), at: 40.days.ago)
    scan(
      bob,
      terms(runs: found("請洽", 1, "請洽櫃檯"), unknown: found("請洽", 1, "請洽櫃檯")),
      at: 40.days.ago
    )
    Scan.create!(user: bob, day: Date.current, bytes: 1, width: 1, height: 1, state: :done, text: "y")
  end

  it "ranks candidates by distinct scans, then learners, with the newest example" do
    rows = described_class.new(days: 7).candidates

    expect(rows.map(&:to_h)).to(
      eq(
        [
          {text: "湯屋", kind: "run", scans: 2, learners: 1, example: "新湯屋開幕"},
          {text: "㵘", kind: "unknown", scans: 1, learners: 1, example: "請㵘"}
        ]
      )
    )
  end

  it "widens the window and counts distinct learners across all time" do
    rows = described_class.new(days: nil).candidates.index_by(&:text)

    expect(rows["湯屋"]).to(have_attributes(scans: 3, learners: 2))
    expect(rows["請洽"]).to(have_attributes(kind: "run,unknown", scans: 1, learners: 1))
    expect(described_class.new(days: 30).candidates.map(&:text)).to(eq(%w[湯屋 㵘]))
  end

  it "sums word and character counts and counts the scans they came from" do
    report = described_class.new(days: 7)

    expect(report.words.map(&:to_h)).to(
      eq([{text: "溫泉", count: 3, scans: 2, learners: 1}, {text: "旅館", count: 1, scans: 1, learners: 1}])
    )
    expect(report.characters.map(&:to_h)).to(eq([{text: "湯", count: 4, scans: 2, learners: 2}]))
  end

  it "writes the candidates as TSV without tabs or line breaks inside a cell" do
    scan(ann, terms(runs: found("分隔", 1, "a\tb\nc")))

    lines = described_class.new(days: 7).candidates_tsv.lines

    expect(lines.first(2)).to(eq(["text\tkind\tscans\tlearners\texample\n", "湯屋\trun\t2\t1\t新湯屋開幕\n"]))
    expect(lines.drop(2)).to(contain_exactly("㵘\tunknown\t1\t1\t請㵘\n", "分隔\trun\t1\t1\ta b c\n"))
  end

  it "reads a window from a parameter" do
    expect(described_class.window("7")).to(eq(7))
    expect(described_class.window("all")).to(be_nil)
    expect(described_class.window(nil)).to(eq(described_class::DEFAULT_WINDOW))
    expect(described_class.window("-3")).to(eq(described_class::DEFAULT_WINDOW))
  end
end
