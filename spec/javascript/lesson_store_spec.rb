# frozen_string_literal: true

require "rails_helper"
require "open3"

RSpec.describe "The lesson store of the course page" do
  let(:module_path) { Rails.root.join("app/javascript/lib/lesson_store.js").to_s }
  let(:bun) {
    ENV.fetch("PATH").split(File::PATH_SEPARATOR).map { |dir| File.join(dir, "bun") }.find { |path|
      File.executable?(path)
    }
  }

  def evaluate(expression)
    skip("bun is not installed") unless bun
    script = "import { storedTally, mergedAnswers, safeReturn, starterPlace } from #{module_path.to_json}; " \
      "console.log(JSON.stringify(#{expression}));"
    output, status = Open3.capture2e(bun, "--eval", script)
    raise output unless status.success?

    JSON.parse(output.lines.last)
  end

  it "counts only the answered tasks that are on the page, each once" do
    expect(evaluate("storedTally({a: true, b: false, gone: true}, [\"a\", \"b\", \"c\", \"a\"])")).to(
      eq("correct" => 1, "answered" => 2)
    )
  end

  it "lets the server's first answers win and drops anything that is not a verdict" do
    expect(evaluate("mergedAnswers({a: false}, {a: true, b: true, c: \"yes\"})")).to(eq("a" => false, "b" => true))
  end

  it "only goes back to a path on this site" do
    expect(evaluate("safeReturn({href: \"/en/course/hello#words\", label: \"Lesson 1\"})")).to(
      eq("href" => "/en/course/hello#words", "label" => "Lesson 1")
    )
    expect(evaluate("[safeReturn({href: \"//evil.example\"}), safeReturn({href: \"https://x.y\"}), safeReturn(null)]"))
      .to(
        eq([nil, nil, nil])
      )
  end

  it "takes a starter lesson up again at the step and with the answers it was left with" do
    saved = "{index: 2, steps: 5, results: {symbols: {a: true, b: \"x\"}, words: {1: false}}}"

    expect(evaluate("starterPlace(#{saved}, 5)")).to(
      eq("index" => 2, "results" => {"symbols" => {"a" => true}, "words" => {"1" => false}})
    )
  end

  it "starts a starter lesson afresh when nothing fits what was saved" do
    expect(evaluate("[{}, {index: 5, steps: 5}, {index: 1, steps: 4}].map((saved) => starterPlace(saved, 5))")).to(
      eq([nil, nil, nil])
    )
  end
end
