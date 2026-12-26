# frozen_string_literal: true

require "rails_helper"

RSpec.describe Graded::Library do
  let(:series) { described_class.texts("taiwan") }

  it "sorts the stories about Taiwan from easy to hard" do
    ranks = series.map { |text| Graded::Levels.ids.index(text.level) }

    expect(series.size).to(eq(33))
    expect(ranks).to(eq(ranks.sort))
  end

  it "counts the series among all texts but leaves them out of the levels" do
    expect(described_class.levels & described_class::SERIES).to(be_empty)
    expect(described_class.all.map(&:id).uniq.size).to(eq(described_class.all.size))
    expect(described_class.levels.flat_map { |id| described_class.texts(id) }.filter_map(&:series)).to(be_empty)
  end

  it "walks forth and back inside a series, and from level to level, without mixing them" do
    expect(series.map { |text| described_class.following(text) }).to(eq([*series.drop(1), nil]))
    expect(series.map { |text| described_class.previous(text) }).to(eq([nil, *series[0..-2]]))

    first, second = described_class.levels.first(2).map { |id| described_class.texts(id) }
    expect(described_class.following(first.last)).to(eq(second.first))
    expect(described_class.following(described_class.texts(described_class.levels.last).last)).to(be_nil)
  end
end
