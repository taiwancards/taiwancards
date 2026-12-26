# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::TaiwanMap do
  it "knows the borders of every county and township" do
    areas = described_class.config["areas"]

    expect(areas.keys.count { |key| key.end_with?("|") }).to(eq(22))
    expect(areas.size).to(eq(390))
    expect(areas.values).to(all(satisfy { |west, south, east, north| west < east && south < north }))
  end

  it "puts every kind of place into a group the page can show" do
    expect(described_class.config["groups"].values.uniq).to(contain_exactly(*MapHelper::GROUPS, "area"))
    expect(described_class.config["words"].keys - described_class.config["groups"].keys).to(be_empty)
  end
end
