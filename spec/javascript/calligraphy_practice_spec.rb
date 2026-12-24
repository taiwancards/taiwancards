# frozen_string_literal: true

require "rails_helper"
require "open3"

RSpec.describe "The sums behind the calligraphy aids" do
  let(:bun) {
    ENV.fetch("PATH").split(File::PATH_SEPARATOR).map { |dir| File.join(dir, "bun") }.find { |path|
      File.executable?(path)
    }
  }

  def evaluate(file, names, expression)
    skip("bun is not installed") unless bun
    path = Rails.root.join("app/javascript/lib/#{file}.js").to_s
    script = "import { #{names} } from #{path.to_json}; console.log(JSON.stringify(#{expression}));"
    output, status = Open3.capture2e(bun, "--eval", script)
    raise output unless status.success?

    JSON.parse(output.lines.last)
  end

  def cells_for(*lengths)
    evaluate(
      "brush_size",
      "largestCell",
      "#{lengths.to_json}.map((text) => largestCell(text, 1.5, [20, 30, 40, 60, 70, 80]))"
    )
  end

  def placed(expression)
    evaluate("placement", "START, moved, pinched", expression).transform_values { |value| value.round(6) }
  end

  it "rounds the largest character down to a cell the sheets offer" do
    expect(cells_for("4", "5", "3,9", "2.0", "9", "４")).to(eq([60, 70, 40, 30, 80, 60]))
  end

  it "answers nothing to an empty or senseless length" do
    expect(cells_for("", " ", "0", "1", "-4", "abc", "4cm", "400")).to(all(be_nil))
  end

  it "keeps the middle of the model inside the photo" do
    expect(placed("moved(START, 0.9, -0.1, { x: 0.5, y: 0.6 })")).to(
      eq("x" => 0.5, "y" => -0.1, "size" => 1, "turn" => 0)
    )
  end

  it "sizes and turns the model around the point between two fingers" do
    fingers = "[{ x: 0, y: 0 }, { x: 0.2, y: 0 }]"
    spread = "[{ x: 0.1, y: -0.2 }, { x: 0.1, y: 0.2 }]"

    expect(placed("pinched(START, #{fingers}, #{spread}, { x: 0.5, y: 0.5 })")).to(
      eq("x" => 0.1, "y" => -0.2, "size" => 2, "turn" => 90)
    )
  end
end
