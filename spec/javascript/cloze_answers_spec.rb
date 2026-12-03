# frozen_string_literal: true

require "rails_helper"
require "open3"

RSpec.describe "The answer rules of the cloze tasks" do
  let(:module_path) { Rails.root.join("app/javascript/lib/cloze_answers.js").to_s }
  let(:bun) {
    ENV.fetch("PATH").split(File::PATH_SEPARATOR).map { |dir| File.join(dir, "bun") }.find { |path|
      File.executable?(path)
    }
  }

  def evaluate(expression)
    skip("bun is not installed") unless bun
    script = "import { gapFor, clozeVerdict } from #{module_path.to_json}; console.log(JSON.stringify(#{expression}));"
    output, status = Open3.capture2e(bun, "--eval", script)
    raise output unless status.success?

    JSON.parse(output.lines.last)
  end

  it "puts a word into the first empty gap when no gap was tapped" do
    expect(evaluate("gapFor(['茶', null, null], null)")).to(eq(1))
  end

  it "puts a word into the gap tapped before while that gap is empty" do
    expect(evaluate("gapFor([null, null, null], 2)")).to(eq(2))
    expect(evaluate("gapFor(['茶', null, null], 0)")).to(eq(1))
  end

  it "has no gap to fill once every gap holds a word" do
    expect(evaluate("gapFor(['茶', '水'], null)")).to(be_nil)
  end

  it "waits for the last gap before judging" do
    expect(evaluate("clozeVerdict(['喜歡', null], ['喜歡', '茶'])")).to(be_nil)
  end

  it "judges every gap on its own once all are filled" do
    expect(evaluate("clozeVerdict(['喜歡', '水'], ['喜歡', '茶'])")).to(eq([true, false]))
    expect(evaluate("clozeVerdict(['喜歡', '茶'], ['喜歡', '茶'])")).to(eq([true, true]))
  end

  it "takes either copy of a word the bank lists twice" do
    expect(evaluate("clozeVerdict(['茶', '茶'], ['茶', '茶'])")).to(eq([true, true]))
  end
end
