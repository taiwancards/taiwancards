# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::HandwritingBuild do
  let(:dir) { Pathname(Dir.mktmpdir) }
  let(:source) { dir.join("graphics.txt") }
  let(:target) { dir.join("json/hanzilookup-moe.json") }
  let(:received) { [] }

  let(:analyzer) do
    lambda do |drawings|
      received.concat(drawings)
      drawings.map { |character, strokes| [character, strokes.map { |_points| [[64, 180, 8, 7]] }] }
    end
  end

  after { FileUtils.rm_rf(dir) }

  def place(*records)
    source.write(
      records
        .map { |character, medians|
          "#{JSON.generate({"character" => character, "strokes" => [], "medians" => medians})}\n"
        }
        .join
    )
  end

  def build(with = analyzer) = described_class.new(source:, target:, analyzer: with).call

  def written = JSON.parse(target.read)

  def bytes = Base64.strict_decode64(written["substrokes"]).bytes

  let(:line) { [[100, 400], [900, 400]] }

  it "hands the analysis Ministry medians on the recognizer's 256 canvas, top down" do
    place(["一", [line]])

    build

    expect(received).to(eq([["一", [[[25, 125], [225, 125]]]]]))
  end

  it "orders characters by stroke count and then by code point, with byte offsets of three per substroke" do
    place(["三", [line, line, line]], ["二", [line, line]], ["一", [line]], ["丁", [line, line]])

    result = build

    expect(result).to(eq(described_class::Result.new(characters: 4, substrokes: 8)))
    expect(written["chars"]).to(eq([["一", 1, 1, 0], ["丁", 2, 2, 3], ["二", 2, 2, 9], ["三", 3, 3, 15]]))
  end

  it "packs direction, length and the centre nibbles into three bytes per substroke" do
    place(["一", [line]])

    build

    expect(bytes).to(eq([64, 180, 0x87]))
  end

  it "refuses an analysis that comes back for another character" do
    place(["一", [line]])

    expect { build(-> (_drawings) { [["二", [[[0, 0, 0, 0]]]]] }) }.to(
      raise_error(described_class::Failure, /out of order/)
    )
    expect(target).not_to(exist)
  end

  it "refuses a substroke that does not fit its byte" do
    place(["一", [line]])

    expect { build(-> (_drawings) { [["一", [[[0, 256, 0, 0]]]]] }) }.to(
      raise_error(described_class::Failure, /out of range/)
    )
  end

  describe(
    "with the recognizer's own analysis",
    if: system(ENV.fetch("BUN", "bun"), "--version", out: File::NULL, err: File::NULL)
  ) do
    it "reads a left-to-right stroke as one rightward substroke centred in its box" do
      place(["一", [line]])

      build(described_class.method(:analyze))

      expect(written["chars"]).to(eq([["一", 1, 1, 0]]))
      expect(bytes).to(eq([0, 180, 0x88]))
    end

    it "splits a stroke at a corner" do
      place(["乙", [[[200, 800], [800, 800], [800, 200]]]])

      build(described_class.method(:analyze))

      expect(written["chars"].first[2]).to(eq(2))
      expect(bytes.each_slice(3).map(&:first)).to(eq([0, 192]))
    end
  end
end
