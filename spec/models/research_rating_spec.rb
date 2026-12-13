# frozen_string_literal: true

require "rails_helper"

RSpec.describe ResearchRating do
  let(:participant) { create(:research_participant) }
  let(:item) {
    Research::Items::Item.new(key: "o0001", text: "要養成好習慣", set: "origin", group: nil, expect: nil)
  }

  def record(**overrides)
    described_class.record!(
      participant:,
      item:,
      verdict: 2,
      marks: [1],
      note: "怪怪的",
      elapsed_ms: 1500,
      batch: 1,
      **overrides
    )
  end

  it "writes one row per participant and sentence however often it is sent" do
    3.times { record }
    record(verdict: 3, marks: [], note: "")

    expect(described_class.sole).to(
      have_attributes(item_key: "o0001", verdict: 3, marks: [], note: nil, elapsed_ms: 1500, batch: 1)
    )
  end

  it "clears a verdict without losing the row" do
    record
    record(verdict: nil)

    expect(described_class.sole.verdict).to(be_nil)
  end

  it "keeps only marks that point at a character of the sentence" do
    record(marks: [5, 0, 0, 6, -1, "2", "x", 3.5])

    expect(described_class.sole.marks).to(eq([0, 2, 5]))
  end

  it "refuses a verdict outside one to four" do
    expect { record(verdict: 5) }.to(raise_error(ArgumentError))
    expect { record(verdict: "great") }.to(raise_error(ArgumentError))
  end

  it "drops timings and batch numbers that cannot be real" do
    record(elapsed_ms: -5, batch: 0)

    expect(described_class.sole).to(have_attributes(elapsed_ms: nil, batch: nil))
  end
end
