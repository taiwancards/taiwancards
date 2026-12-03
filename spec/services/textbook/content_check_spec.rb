# frozen_string_literal: true

require "rails_helper"

RSpec.describe Textbook::ContentCheck do
  let(:fixture) { JSON.parse(file_fixture("textbook/content.json").read) }

  def problems_with
    data = fixture.deep_dup
    yield(data)
    described_class.new(data).call.map(&:to_s)
  end

  def drill(data) = data["grammar"].first["groups"].first

  def exercise(data, kind) = drill(data)["exercises"].find { |row| row["kind"] == kind }

  it "accepts the fixture, which holds every exercise kind" do
    expect(described_class.new(fixture).call).to(be_empty)
  end

  it "refuses an id used twice" do
    expect(problems_with { |data| data["workbook"].last["id"] = "talk" }).to(include("talk: id is used 2 times"))
  end

  it "refuses a missing id" do
    expect(problems_with { |data| data["texts"].first.delete("id") }).to(include("lesson: an id is missing"))
  end

  it "refuses an unknown text kind" do
    expect(problems_with { |data| data["texts"].first["kind"] = "poem" }).to(
      include("talk: unknown text kind \"poem\"")
    )
  end

  it "refuses an unknown section kind" do
    expect(problems_with { |data| data["grammar"].first["sections"].first["kind"] = "story" }).to(
      include("like.sections[0]: unknown section kind \"story\"")
    )
  end

  it "refuses an unknown exercise kind" do
    expect(problems_with { |data| exercise(data, "pair")["kind"] = "match" }).to(
      include("like-drill.exercises[2]: unknown exercise kind \"match\"")
    )
  end

  it "refuses a line without its translation" do
    expect(problems_with { |data| data["texts"].last["lines"][1]["ru"] = " " }).to(include("story[1]: ru is missing"))
  end

  it "refuses a cloze without a gap" do
    expect(problems_with { |data| exercise(data, "cloze")["lines"].first["zh"] = "我喜歡喝茶。" }).to(
      include("like-drill.exercises[0]: cloze has no gap")
    )
  end

  it "refuses a gap answer the bank does not hold as often as the gaps need it" do
    expect(problems_with { |data| exercise(data, "cloze")["lines"].first["zh"] = "我[茶]喝[茶]。" }).to(
      include("like-drill.exercises[0]: gap answers missing from the bank: 茶")
    )
  end

  it "refuses nested and empty brackets" do
    expect(problems_with { |data| exercise(data, "cloze")["lines"].first["zh"] = "我[喜[歡]]喝[]。" }).to(
      include(
        "like-drill.exercises[0]: cloze has nested brackets in 我[喜[歡]]喝[]。",
        "like-drill.exercises[0]: cloze has empty brackets in 我[喜[歡]]喝[]。"
      )
    )
  end

  it "refuses an order task with fewer than two tiles" do
    expect(problems_with { |data| exercise(data, "order").merge!("tiles" => ["他"], "accept" => []) }).to(
      include("like-drill.exercises[1]: order needs at least 2 tiles")
    )
  end

  it "refuses an accepted sentence that is not the tiles rearranged" do
    expect(problems_with { |data| exercise(data, "order")["accept"] = ["他明天去"] }).to(
      include("like-drill.exercises[1]: accepted sentence 他明天去 is not the tiles in another order")
    )
  end

  it "refuses a decoy that equals a tile" do
    expect(problems_with { |data| exercise(data, "order")["decoys"] = ["來"] }).to(
      include("like-drill.exercises[1]: decoy 來 equals a tile")
    )
  end

  it "refuses a pair task with fewer than three pairs" do
    expect(problems_with { |data| exercise(data, "pair")["pairs"].pop }).to(
      include("like-drill.exercises[2]: pair needs at least 3 pairs")
    )
  end

  it "refuses repeated sides in a pair task" do
    expect(problems_with { |data| exercise(data, "pair")["pairs"][1]["right"]["zh"] = "茶" }).to(
      include("like-drill.exercises[2]: pair has repeated right.zh")
    )
    expect(problems_with { |data| exercise(data, "pair")["pairs"][1]["left"]["zh"] = "喝" }).to(
      include("like-drill.exercises[2]: pair has repeated left.zh")
    )
  end

  it "refuses a truth answer that is not a boolean" do
    expect(problems_with { |data| data["workbook"].first["exercises"].first["answer"] = "no" }).to(
      include("wb-read.exercises[0]: truth answer is not a boolean")
    )
  end

  it "refuses a truth statement in a group without a passage" do
    expect(problems_with { |data| data["workbook"].first.delete("passage") }).to(
      include("wb-read.exercises[0]: truth needs a passage in its group")
    )
  end

  it "refuses Latin letters in Mandarin but keeps the established ones" do
    expect(problems_with { |data| data["texts"].first["lines"].first["zh"] = "你喜歡喝tea嗎？" }).to(
      include("talk: Latin letters in Mandarin: 你喜歡喝tea嗎？")
    )
    expect(problems_with { |data| exercise(data, "cloze")["bank"] << "OK" }).to(
      include("like-drill: Latin letters in Mandarin: OK")
    )
    expect(
      problems_with { |data|
        data["texts"].first["lines"].first["zh"] = "我們去KTV，在ATM領錢，搭MRT，買7-11的茶，走3km再走200 m。"
      }
    )
      .to(be_empty)
  end
end
