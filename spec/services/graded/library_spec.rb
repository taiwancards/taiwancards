# frozen_string_literal: true

require "rails_helper"

RSpec.describe Graded::Library do
  let(:series) { described_class.texts("taiwan") }

  it "keeps the Taiwan series in its own order, each text on its own level" do
    expect(series.first(4).map(&:id)).to(eq(%w[w1000-17 w500-12 w500-11 w500-15]))
    expect(series.map(&:tier).tally).to(eq("words500" => 5, "words1000" => 13, "words1500" => 15))
  end

  it "counts the series among all texts but leaves it out of the levels" do
    expect(described_class.tiers).not_to(include("taiwan"))
    expect(described_class.all.size).to(eq(described_class.tiers.sum { |id| described_class.texts(id).size } + 33))
    expect(described_class.all.map(&:id).uniq.size).to(eq(described_class.all.size))
  end

  it "stays inside the series from its first text to its last" do
    expect(series.map { |text| described_class.following(text) }).to(eq([*series.drop(1), nil]))
  end

  it "ends the levels without running into the series" do
    expect(described_class.following(described_class.texts(described_class.tiers.last).last)).to(be_nil)
  end
end
