# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::SchoolLevelImporter do
  let(:scratch) { Pathname(Dir.mktmpdir) }
  let(:path) { scratch.join("school_levels.json") }

  after { scratch.rmtree }

  def import(*rows)
    path.write(JSON.generate(rows))
    described_class.new(path:).call
  end

  it "imports the Taiwan form with its school grade" do
    import({"traditional" => "相片", "pinyin" => "xiàngpiàn", "level" => "基礎-第2級"})
    expect(Lexeme.find_by(text: "相片").data["tbcl_grade"]).to(eq(2))
  end

  it "never creates China vocabulary the official list still carries" do
    import(
      {"traditional" => "那兒", "pinyin" => "nàr", "level" => "基礎-第1級"},
      {"traditional" => "信息", "pinyin" => "xìnxī", "level" => "精熟-第7級"}
    )
    expect(Lexeme.where(text: %w[那兒 信息])).to(be_empty)
  end

  it "takes the lowest level of a homograph and keeps one TBCL source" do
    import(
      {"traditional" => "告訴", "pinyin" => "gàosù", "level" => "基礎-第1*級", "homograph" => 1},
      {"traditional" => "告訴", "pinyin" => "gàosù", "level" => "精熟-第6級", "homograph" => 2}
    )
    lexeme = Lexeme.find_by(text: "告訴")
    expect([lexeme.data["tbcl_grade"], lexeme.data["tbcl_level"], lexeme.sources]).to(
      eq([1, "基礎-第1*級", ["TBCL 1"]])
    )
  end

  it "grades a character by the lower of its character and word levels" do
    import(
      {"traditional" => "表", "level" => "基礎-第2級", "source" => "hanzi"},
      {"traditional" => "表", "pinyin" => "biǎo", "level" => "進階-第4級", "source" => "word"}
    )
    expect(Lexeme.find_by(kind: :character, text: "表").data["tbcl_grade"]).to(eq(2))
  end

  it "withdraws the grade from a word that left the list and keeps the entry" do
    word = create(
      :lexeme,
      kind: :word,
      text: "臺灣",
      sources: ["TBCL 1", "TOCFL Novice1"],
      data: {"tbcl_grade" => 1, "tbcl_band" => "基礎", "tbcl_level" => "基礎-第1級", "tocfl_level" => "Novice1"}
    )
    import({"traditional" => "相片", "pinyin" => "xiàngpiàn", "level" => "基礎-第2級"})
    word.reload
    expect([word.data.keys.grep(/tbcl/), word.sources, word.data["tocfl_level"]]).to(
      eq([[], ["TOCFL Novice1"], "Novice1"])
    )
  end

  it "grades a listed variant spelling only when the entry exists" do
    import(
      {"traditional" => "周日", "pinyin" => "zhōurì", "level" => "基礎-第2*級", "variant_of" => "週日"},
      {
        "traditional" => "櫃台",
        "pinyin" => "guìtái",
        "level" => "進階-第4級",
        "variant_of" => "櫃臺",
        "appendix" => 2
      }
    )
    expect(Lexeme.where(text: %w[周日 櫃台])).to(be_empty)
  end

  it "gives every spelling of an entry the level of the listed one" do
    canonical = create(:lexeme, kind: :collocation, text: "枴杖")
    import({"traditional" => "柺杖", "pinyin" => "guǎizhàng", "level" => "精熟-第6級"})
    expect(canonical.reload.data["tbcl_grade"]).to(eq(6))
  end

  it "marks words listed only in the extended appendix" do
    import({"traditional" => "鸚鵡", "pinyin" => "yīngwǔ", "level" => "精熟-第7級", "appendix" => 2})
    expect(Lexeme.find_by(text: "鸚鵡").data).to(include("tbcl_grade" => 7, "tbcl_extended" => true))
  end
end
