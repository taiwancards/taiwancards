# frozen_string_literal: true

require "rails_helper"

RSpec.describe FestivalsHelper do
  def festival(**fields)
    Huayu::Festivals.all.first.with(latitude: nil, longitude: nil, county: "雲林縣", township: nil, **fields)
  end

  it "opens the township of a festival without a point, or its county" do
    expect(Rack::Utils.parse_query(URI(helper.festival_map_path(festival(township: "四湖鄉"))).query)).to(
      eq("q" => "四湖鄉", "kind" => "township", "county" => "雲林縣", "township" => "四湖鄉")
    )
    expect(Rack::Utils.parse_query(URI(helper.festival_map_path(festival)).query)).to(
      eq("q" => "雲林縣", "kind" => "county", "county" => "雲林縣")
    )
  end

  it "says usually about a single day that the temple still has to announce" do
    day = Date.new(2027, 3, 3)

    expect(helper.festival_when(Huayu::Festivals::Span.new(from: day, to: day, exact: false))).to(
      start_with("usually ")
    )
    expect(helper.festival_when(Huayu::Festivals::Span.new(from: day, to: day, exact: true))).not_to(include("usually"))
  end
end
