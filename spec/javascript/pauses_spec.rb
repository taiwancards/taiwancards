# frozen_string_literal: true

require "rails_helper"
require "open3"

RSpec.describe "The verdict on placed pauses" do
  let(:module_path) { Rails.root.join("app/javascript/lib/pauses.js").to_s }

  def verdict(answer, placed)
    bun = ENV.fetch("PATH").split(File::PATH_SEPARATOR).map { |dir| File.join(dir, "bun") }.find { |path|
      File.executable?(path)
    }
    skip("bun is not installed") unless bun
    script = "import { pauseVerdict } from #{module_path.to_json}; " \
      "console.log(JSON.stringify(pauseVerdict(#{answer.to_json}, #{placed.to_json})));"
    output, status = Open3.capture2e(bun, "--eval", script)
    raise output unless status.success?

    JSON.parse(output.lines.last)
  end

  it "counts the pauses found and the marks that do not belong" do
    expect(verdict([false, true, false, true], [true, true, false, false])).to(
      eq("total" => 2, "found" => 1, "extra" => 1)
    )
  end

  it "accepts a full answer" do
    expect(verdict([false, true], [false, true])).to(eq("total" => 1, "found" => 1, "extra" => 0))
  end
end
