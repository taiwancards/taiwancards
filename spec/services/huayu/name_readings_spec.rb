# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::NameReadings do
  let(:root) { Pathname(Dir.mktmpdir) }

  after { FileUtils.rm_rf(root) }

  def reading(zhuyin, pinyin) = {"zhuyin" => zhuyin, "pinyin" => pinyin}

  it "writes the readings of the Ministry's characters into a file named by its contents" do
    create(:lexeme, kind: :character, text: "丹", readings: reading("ㄉㄢ", "dān"))
    create(
      :lexeme,
      kind: :character,
      text: "華",
      readings: reading("ㄏㄨㄚˊ", "huá"),
      data: {"readings" => [reading("ㄏㄨㄚˊ", "huá"), reading("ㄏㄨㄚ", "Huā"), reading("", "huà")]}
    )
    stale = root.join("json", "name-readings-00000000.json")
    stale.dirname.mkpath
    stale.write("{}")

    result = described_class.new(directory: root.join("json"), pointer: root.join("pointer.json")).call

    asset = root.join("json", result[:asset])
    expect(result[:asset]).to(match(/\Aname-readings-\h{8}\.json\z/))
    expect(JSON.parse(asset.read)).to(eq("丹" => "ㄉㄢ dān", "華" => "ㄏㄨㄚˊ huá|ㄏㄨㄚ huā"))
    expect(stale).not_to(exist)
    expect(JSON.parse(root.join("pointer.json").read)).to(eq("asset" => result[:asset], "characters" => 2))
  ensure
    described_class::DATA.reset!
  end
end
