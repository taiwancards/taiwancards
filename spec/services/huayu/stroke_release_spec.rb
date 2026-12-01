# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::StrokeRelease do
  let(:root) { Pathname(Dir.mktmpdir) }
  let(:target) { root.join("release") }
  let(:source) { root.join("graphics.txt") }
  let(:list) { root.join("characters.json") }
  let(:one) { {"character" => "一", "strokes" => ["M 0 0 Z"], "medians" => [[[0, 0], [64, 0]]]} }
  let(:two) {
    {"character" => "二", "strokes" => ["M 0 0 Z", "M 1 1 Z"], "medians" => [[[0, 0], [1, 0]], [[1, 1], [2, 1]]]}
  }

  before do
    source.write([one, two].map { |record| "#{JSON.generate(record)}\n" }.join)
    list.write(JSON.generate([["二", "A00008"], ["一", nil]]))
  end

  after { FileUtils.rm_rf(root) }

  def release = described_class.new(target:, source:, list:).call

  it "writes one hanzi-writer file per character with only strokes and medians" do
    expect(release).to(eq(described_class::Result.new(characters: 2, removed: 0)))
    expect(JSON.parse(target.join("data/二.json").read)).to(eq(two.except("character")))
    expect(target.join("data/一.json").read).to(start_with("{\"strokes\":"))
  end

  it "copies the bulk file unchanged" do
    release

    expect(target.join("graphics.jsonl").read).to(eq(source.read))
  end

  it "indexes stroke counts and Ministry codes in the Ministry's order, one character per line" do
    release

    expect(target.join("index.json").read).to(
      eq("{\n  \"二\": {\"strokes\": 2, \"moe\": \"A00008\"},\n  \"一\": {\"strokes\": 1, \"moe\": null}\n}\n")
    )
  end

  it "removes a stale review and a character file that is no longer in the source" do
    target.join("data").mkpath
    target.join("data/三.json").write("{}")
    target.join("review.json").write("{}")

    expect(release.removed).to(eq(1))
    expect(target.join("data").children.map { |file| file.basename.to_s }).to(contain_exactly("一.json", "二.json"))
    expect(target.join("review.json")).not_to(exist)
  end

  it "refuses a package that is not exactly the Ministry's list and writes nothing" do
    list.write(JSON.generate([["二", "A00008"], ["三", "A00004"], ["三", "A00004"]]))

    expect { release }.to(
      raise_error(
        described_class::Mismatch,
        /more than once: 三.*not in the Ministry list: 一.*not in the stroke file: 三/
      )
    )
    expect(target).not_to(exist)
  end
end
