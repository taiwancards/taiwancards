# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::Festivals do
  def span(rule, today)
    row = described_class::DATA.value.first.merge("rule" => rule)
    allow(described_class::DATA).to(receive(:value).and_return([row]))
    described_class.all.first.next_span(today)
  end

  it "converts a lunar date that ends in the next lunar year" do
    rule = {"type" => "lunar", "month" => 12, "day" => 24, "end" => {"month" => 1, "day" => 4}}

    expect(span(rule, Date.new(2026, 12, 25))).to(
      have_attributes(from: Date.new(2027, 1, 31), to: Date.new(2027, 2, 9), exact: true)
    )
  end

  it "skips the years in which a festival of several years is not held" do
    rule = {"type" => "cyclic", "calendar" => "lunar", "month" => 3, "day" => 15, "interval" => 3, "base_year" => 2024}

    expect(span(rule, Date.new(2027, 5, 1)).from.year).to(eq(2030))
  end

  it "gives a season when the temple announces the day" do
    rule = {"type" => "announced", "usual" => {"calendar" => "gregorian", "month" => 2}}

    expect(span(rule, Date.new(2026, 12, 25))).to(
      have_attributes(from: Date.new(2027, 2, 1), to: Date.new(2027, 2, 28), exact: false)
    )
  end

  it "ends a month of rites on the last day when the lunar month has 29 days" do
    rule = {"type" => "lunar", "month" => 7, "day" => 1, "end" => {"month" => 7, "day" => 30}}

    expect(span(rule, Date.new(2029, 1, 1))).to(have_attributes(from: Date.new(2029, 8, 10), to: Date.new(2029, 9, 7)))
  end

  it "keeps a festival that is going on today and orders the rest by date" do
    today = Date.new(2027, 2, 20)
    spans = described_class.upcoming(today).map(&:last)

    expect(spans.map(&:to)).to(all(be >= today))
    expect(spans.map { |found| [found.from, today].max }).to(eq(spans.map { |found| [found.from, today].max }.sort))
  end

  it "tells every festival in every language with a county and words" do
    expect(described_class.all).to(
      all(
        satisfy { |festival|
          Locales::STORED.all? { |key| festival.names[key].present? && festival.summaries[key].present? } &&
            festival.county.present? &&
            festival.words.any?
        }
      )
    )
  end
end
