# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CharacterSupplementer do
  let(:dir) { Pathname(Dir.mktmpdir) }
  let(:list) { dir.join("characters.json") }
  let(:io) { StringIO.new }

  before do
    create(:lexeme, :character, text: "一", data: {"moe_index" => 40, "char_set" => "常用"})
    list.write(JSON.generate([["一", "A00001"], ["硓", nil], ["广", "A00095"], ["𥑮", nil]]))
  end

  after { FileUtils.rm_rf(dir) }

  let(:filled) { [] }

  def supplementer = described_class.new(io:, list:, readings: -> (scope) { filled.concat(scope.pluck(:text)) })

  def character(text) = Lexeme.find_by(kind: :character, text:)

  it "adopts the Ministry list characters that have no row, after the last index and in code point order" do
    expect(supplementer.call).to(eq(3))

    expect(%w[广 硓 𥑮].map { |text| character(text).data }).to(
      eq(
        [
          {"moe_index" => 41, "char_set" => "補遺"},
          {"moe_index" => 42, "char_set" => "補遺"},
          {"moe_index" => 43, "char_set" => "補遺"}
        ]
      )
    )
    expect(character("硓").sources).to(eq(["MOE 筆順"]))
    expect(io.string).to(include("from the Ministry stroke list: 3 (广硓𥑮)"))
  end

  it "hands only the rows it created to the reading fill" do
    supplementer.call

    expect(filled).to(contain_exactly("广", "硓", "𥑮"))
  end

  it "does not call the reading fill when nothing is missing" do
    supplementer.call
    filled.clear

    supplementer.call

    expect(filled).to(be_empty)
  end

  it "never rejects a Ministry list character as simplified and still rejects one off the list" do
    create(:lexeme, :sentence, text: "广这")

    supplementer.call

    expect(character("广").sources).to(eq(["MOE 筆順"]))
    expect(character("这")).to(be_nil)
    expect(io.string).to(include("rejected as simplified: 1 (这)"))
  end

  it "names both origins when a word uses a character the Ministry also lists" do
    create(:lexeme, text: "硓𥑮")

    supplementer.call

    expect(character("硓").sources).to(eq(["corpus", "MOE 筆順"]))
  end

  it "sees drift while a Ministry list character has no row and none after adopting it" do
    expect(supplementer).to(be_drift)

    supplementer.call

    expect(supplementer).not_to(be_drift)
  end

  it "works from the corpus alone when the list is absent" do
    list.delete
    create(:lexeme, text: "硓石")

    expect(supplementer).to(be_drift)
    expect(supplementer.call).to(eq(2))
    expect(character("硓").sources).to(eq(["corpus"]))
    expect(character("广")).to(be_nil)
    expect(io.string).not_to(include("Ministry"))
  end
end
