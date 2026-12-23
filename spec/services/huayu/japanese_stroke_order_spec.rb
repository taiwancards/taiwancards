# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::JapaneseStrokeOrder do
  before { described_class.reset! }

  after { described_class.reset! }

  let(:rows) { described_class::DATA.value.fetch("characters") }

  it "lists only characters Japan writes in the same shape" do
    rows.each_key { |text| expect(Huayu::KanjiBridge.character(text)).to(be_same, text) }
  end

  it "explains every character by a rule it knows or by a note" do
    ids = described_class.rules.map(&:id)

    rows.each do |text, row|
      expect(row["rules"] - ids).to(be_empty, text)
      expect(row["rules"].any? || row["note"].present?).to(be(true), text)
    end
  end

  it "gives the stroke count of Taiwan as the writing check has it" do
    rows.each do |text, row|
      next unless row["strokes"]

      expect(row["strokes"].first).to(eq(Huayu::StrokeData.count(text)), text)
    end
  end

  it "returns nothing for a character with one common order" do
    expect(described_class.for("左")).to(be_nil)
  end
end
