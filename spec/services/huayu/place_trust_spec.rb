# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::PlaceTrust do
  let(:words) {
    %w[公里 通路 道路 龍宮 文化 合作 中山 民族 財神 媽祖 師範 文化村 玉里 三峽].to_set
  }
  let(:trust) { described_class.new(words:, blocked: %w[東門街].to_set, places: %w[玉里 三峽].to_set) }

  {
    "a name shorter than three characters" => %w[溪畔 settlement page],
    "a word of the dictionary" => %w[文化村 village page],
    "a word that never splits text" => %w[東門街 road page],
    "a number with a unit" => %w[十公里 settlement page],
    "a numbered road" => %w[八德路 road page],
    "a village whose name starts with a numeral" => %w[三民里 village chained],
    "a name without a place suffix" => %w[運動公園 park page],
    "a stem of one character" => %w[舊車站 station_rail page],
    "a name that ends in an ordinary word" => %w[聯外道路 road page],
    "a road named with an ordinary word" => %w[中山路 road free],
    "a village named with an ordinary word" => %w[合作里 village cued],
    "a temple named with an ordinary word" => %w[財神廟 temple page],
    "a stem that is itself a place" => %w[三峽老街 sight free],
    "a proper name with a place suffix" => %w[長橋里 village free]
  }.each do |case_name, (name, kind, expected)|
    it "gives #{expected} to #{case_name}" do
      expect(trust.call(name, kind)).to(eq(expected))
    end
  end
end
