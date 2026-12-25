# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::PlacePopulation do
  before do
    allow(described_class::DATA).to(
      receive(:value).and_return(
        "month" => "2026-11",
        "rows" => {"臺北市||" => [2_417_792, 1_084_831], "新北市|板橋區|留侯里" => [1601, 728]}
      )
    )
  end

  def place(text, kind, county, township = nil)
    described_class.for(Place.new(text:, kind:, county:, township:, trust: "page"))
  end

  it "counts the people of a county and of a village" do
    expect(place("臺北市", "county", "臺北市")).to(have_attributes(people: 2_417_792, month: Date.new(2026, 11)))
    expect(place("留侯里", "village", "新北市", "板橋區")).to(have_attributes(people: 1601, households: 728))
  end

  it "says nothing about a namesake elsewhere or a place nobody is counted in" do
    expect(place("留侯里", "village", "臺中市", "東區")).to(be_nil)
    expect(place("留侯里", "temple", "新北市", "板橋區")).to(be_nil)
  end
end
