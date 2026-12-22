# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::MetroMap do
  let(:cities) { described_class.cities.index_by(&:key) }

  it "has as many stations on every line as the operators list" do
    counts = described_class.cities.flat_map(&:lines).to_h { |line| [line.name, line.ids.size] }

    expect(counts).to(
      eq(
        "文湖線" => 24,
        "淡水信義線" => 29,
        "松山新店線" => 20,
        "中和新蘆線" => 26,
        "板南線" => 23,
        "環狀線" => 14,
        "三鶯線" => 12,
        "淡海輕軌" => 14,
        "安坑輕軌" => 9,
        "桃園機場捷運" => 22,
        "綠線" => 18,
        "紅線" => 25,
        "橘線" => 14,
        "環狀輕軌" => 38
      )
    )
  end

  it "tells light rail from metro" do
    light = described_class.cities.flat_map(&:lines).select { |line| line.kind == "light_rail" }

    expect(light.map(&:name)).to(eq(%w[淡海輕軌 安坑輕軌 環狀輕軌]))
  end

  it "keeps stations that share a name apart" do
    taipei = described_class.station("TRTC-BL18")
    taichung = described_class.station("TMRT-110")

    expect([taipei.name, taichung.name].uniq).to(eq(["市政府"]))
    expect([taipei.en, taichung.en]).to(eq(["Taipei City Hall", "Taichung City Hall"]))
  end

  it "gives every station a name, a reading, both official names and a place" do
    described_class.cities.flat_map(&:stations).each do |station|
      expect(station.reading.values).to(all(be_present), station.name)
      expect([station.en, station.ja]).to(all(be_present), station.name)
      expect([station.lat, station.lon]).to(all(be_a(Float)), station.name)
    end
  end

  it "labels every station without an overlap" do
    cities.each_value do |city|
      labels = city.labels

      expect(labels.keys).to(match_array(city.stations.map(&:key)))
      expect(labels.values.combination(2).count { |one, other| one.overlaps?(other) }).to(eq(0), city.key)
    end
  end

  it "finds the lines a station leads to" do
    names = described_class.transfers_from(described_class.station("KRTC-R6")).map { |line, id| [line.name, id] }

    expect(names).to(eq([["環狀輕軌", "KLRT-C3"]]))
  end
end
