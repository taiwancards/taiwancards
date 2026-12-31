# frozen_string_literal: true

require "rails_helper"
require "open3"

RSpec.describe "The arrows between an old phrase and its modern form" do
  let(:module_path) { Rails.root.join("app/javascript/lib/bridge_arrows.js").to_s }
  let(:frame) { {left: 10, top: 10} }
  let(:old) { {left: 10, right: 30, top: 10, bottom: 30} }

  def evaluate(expression)
    bun = ENV.fetch("PATH").split(File::PATH_SEPARATOR).map { |dir| File.join(dir, "bun") }.find { |path|
      File.executable?(path)
    }
    skip("bun is not installed") unless bun
    script = "import { arrowPath, linkedPairs } from #{module_path.to_json}; " \
      "console.log(JSON.stringify(#{expression}));"
    output, status = Open3.capture2e(bun, "--eval", script)
    raise output unless status.success?

    JSON.parse(output.lines.last)
  end

  it "pairs each modern word with every old word it comes from and leaves added words alone" do
    expect(evaluate('linkedPairs(["0", "", "1,2"])')).to(eq([[0, 0], [1, 2], [2, 2]]))
  end

  it "runs down between rows and across between columns" do
    below = {left: 50, right: 70, top: 70, bottom: 90}
    beside = {left: 90, right: 110, top: 50, bottom: 70}

    expect(evaluate("arrowPath(#{old.to_json}, #{below.to_json}, #{frame.to_json}, false)")).to(
      start_with("M10 22").and(include("L50 58"))
    )
    expect(evaluate("arrowPath(#{old.to_json}, #{beside.to_json}, #{frame.to_json}, true)")).to(
      start_with("M22 10").and(include("L78 50"))
    )
  end
end
