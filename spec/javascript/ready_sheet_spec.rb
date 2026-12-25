# frozen_string_literal: true

require "rails_helper"
require "open3"

RSpec.describe "Choosing the ready file of a character table" do
  let(:module_path) { Rails.root.join("app/javascript/lib/ready_sheet.js").to_s }
  let(:bun) {
    ENV.fetch("PATH").split(File::PATH_SEPARATOR).map { |dir| File.join(dir, "bun") }.find { |path|
      File.executable?(path)
    }
  }
  let(:shown) do
    {
      columns: %w[sentence radical],
      paper: "a4",
      readings: "zhuyin",
      ready: %w[radical sentence],
      files: {zhuyin: "/one.pdf", pinyin: "/two.pdf"}
    }
  end

  def file(**changes)
    skip("bun is not installed") unless bun
    script = <<~JS
      import { readyFile } from #{module_path.to_json};
      console.log(JSON.stringify(readyFile(#{shown.merge(changes).to_json})));
    JS
    output, status = Open3.capture2e(bun, "--eval", script)
    raise output unless status.success?

    JSON.parse(output.lines.last)
  end

  it "downloads the file of the reading that is shown when the ready columns are" do
    expect(file).to(eq("/one.pdf"))
    expect(file(readings: "pinyin")).to(eq("/two.pdf"))
  end

  it "prints for any other set of columns, paper or readings" do
    expect(file(columns: %w[radical])).to(be_nil)
    expect(file(columns: %w[radical sentence cangjie])).to(be_nil)
    expect(file(columns: %w[radical cangjie])).to(be_nil)
    expect(file(paper: "letter")).to(be_nil)
    expect(file(readings: "off")).to(be_nil)
  end

  it "prints where the file was not built" do
    expect(file(files: {})).to(be_nil)
  end
end
