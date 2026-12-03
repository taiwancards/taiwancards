# frozen_string_literal: true

require "rails_helper"
require "open3"

RSpec.describe "The answer rules of the course tasks" do
  let(:module_path) { Rails.root.join("app/javascript/lib/course_answers.js").to_s }
  let(:bun) {
    ENV.fetch("PATH").split(File::PATH_SEPARATOR).map { |dir| File.join(dir, "bun") }.find { |path|
      File.executable?(path)
    }
  }

  def evaluate(expression)
    skip("bun is not installed") unless bun
    script = "import { orderSolved, pairsVerdict } from #{module_path.to_json}; console.log(JSON.stringify(#{expression}));"
    output, status = Open3.capture2e(bun, "--eval", script)
    raise output unless status.success?

    JSON.parse(output.lines.last)
  end

  let(:chunks) { %w[安安 妳 也 是 臺中 人 嗎] }

  def solved(placed) = evaluate("orderSolved(#{placed.to_json}, #{chunks.to_json})")

  it "takes an order answer that is exactly the sentence's chunks in order" do
    expect(solved(chunks)).to(be(true))
  end

  it "rejects the chunks in a wrong order" do
    expect(solved(%w[妳 安安 也 是 臺中 人 嗎])).to(be(false))
  end

  it "rejects the right order with an extra tile added anywhere" do
    expect(solved(chunks + ["呢"])).to(be(false))
    expect(solved(chunks.dup.insert(3, "進"))).to(be(false))
  end

  it "rejects an extra tile placed instead of a chunk" do
    expect(solved(chunks[0..-2] + ["呢"])).to(be(false))
  end

  it "rejects a sentence left unfinished" do
    expect(solved(chunks.first(4))).to(be(false))
    expect(solved([])).to(be(false))
  end

  it "accepts either copy of a chunk that occurs twice" do
    twice = %w[這 是 我 爸爸 這 是 我 媽媽]

    expect(evaluate("orderSolved(#{twice.to_json}, #{twice.to_json})")).to(be(true))
  end

  it "takes another sentence the lesson accepts for the same tiles" do
    accepted = %w[明天他來]

    expect(evaluate("orderSolved(#{%w[明天 他 來].to_json}, #{%w[他 明天 來].to_json}, #{accepted.to_json})"))
      .to(be(true))
    expect(evaluate("orderSolved(#{%w[來 他 明天].to_json}, #{%w[他 明天 來].to_json}, #{accepted.to_json})"))
      .to(be(false))
    expect(evaluate("orderSolved([], #{%w[他].to_json}, #{[""].to_json})")).to(be(false))
  end

  it "calls a pair task correct once every pair is joined, whatever slips came before, and waits until then" do
    expect(evaluate("[pairsVerdict(3, 4), pairsVerdict(4, 4)]")).to(eq([nil, true]))
  end
end
