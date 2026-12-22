# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::RadicalImporter do
  it "imports canonical radicals and links characters via variant normalization" do
    create(:lexeme, :character, text: "海", data: {"radical" => "氵"})
    create(:lexeme, :character, text: "打", data: {"radical" => "扌"})
    create(:lexeme, :character, text: "一", data: {"radical" => "一"})

    result = described_class.new.call

    expect(result[:radicals]).to(eq(214))
    expect(result[:unmatched]).to(be_empty)

    water = Lexeme.find_by!(kind: :radical, text: "水")
    expect(water.data["number"]).to(eq(85))
    expect(Lexeme.find_by(text: "海").data["radical_canonical"]).to(eq("水"))
    expect(Lexeme.find_by(text: "海").data["radical_number"]).to(eq(85))
    expect(Lexeme.find_by(text: "打").data["radical_canonical"]).to(eq("手"))
  end

  it "links a right-hand 阝 to 邑 and a left-hand one to 阜" do
    create(:lexeme, :character, text: "都", data: {"radical" => "阝", "decomposition" => "⿰者阝"})
    create(:lexeme, :character, text: "陽", data: {"radical" => "阝", "decomposition" => "⿰阝昜"})

    described_class.new.call

    expect(Lexeme.find_by(text: "都").data.values_at("radical_canonical", "radical_number")).to(eq(["邑", 163]))
    expect(Lexeme.find_by(text: "陽").data.values_at("radical_canonical", "radical_number")).to(eq(["阜", 170]))
  end

  it "takes the Ministry radical over the Make Me a Hanzi one" do
    create(:lexeme, :character, text: "居", data: {"radical" => "户"})
    create(:lexeme, :character, text: "要", data: {"radical" => "覀"})

    described_class.new.call

    expect(Lexeme.find_by(text: "居").data.values_at("radical", "radical_canonical", "radical_number")).to(
      eq(["尸", "尸", 44])
    )
    expect(Lexeme.find_by(text: "要").data.values_at("radical", "radical_number")).to(eq(["襾", 146]))
  end

  it "removes a radical the list no longer names" do
    create(:lexeme, kind: :radical, text: "犭", data: {"number" => 94})

    result = described_class.new.call

    expect(result[:pruned]).to(eq(1))
    expect(Lexeme.where(kind: :radical).count).to(eq(214))
    expect(Lexeme.where(kind: :radical, text: "犬")).to(exist)
  end
end
