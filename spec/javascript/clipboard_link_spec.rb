# frozen_string_literal: true

require "rails_helper"
require "open3"

RSpec.describe "Copying a share link to the clipboard" do
  let(:module_path) { Rails.root.join("app/javascript/lib/clipboard_link.js").to_s }
  let(:bun) {
    ENV.fetch("PATH").split(File::PATH_SEPARATOR).map { |dir| File.join(dir, "bun") }.find { |path|
      File.executable?(path)
    }
  }

  def run(body)
    skip("bun is not installed") unless bun
    script = <<~JS
      import { copyLink } from #{module_path.to_json};
      const written = [];
      class Item { constructor(parts) { this.parts = parts; } }
      const rich = { write: async (items) => written.push(await (await items[0].parts["text/plain"]).text()), writeText: async (text) => written.push("plain:" + text) };
      const plainOnly = { writeText: async (text) => written.push("plain:" + text) };
      const refusing = { write: async () => { throw new Error("denied"); }, writeText: async (text) => written.push("plain:" + text) };
      let outcome = "copied";
      try { #{body} } catch (error) { outcome = "failed"; }
      console.log(JSON.stringify({ outcome, written }));
    JS
    output, status = Open3.capture2e(bun, "--eval", script)
    raise output unless status.success?

    JSON.parse(output.lines.last)
  end

  it "hands the clipboard a pending item so Safari keeps the click that started it" do
    expect(run("await copyLink(Promise.resolve('https://x/s/abc'), rich, Item);")).to(
      eq({"outcome" => "copied", "written" => ["https://x/s/abc"]})
    )
  end

  it "writes plain text once the link arrives when the browser has no clipboard items" do
    expect(run("await copyLink(Promise.resolve('https://x/s/abc'), plainOnly, undefined);")).to(
      eq({"outcome" => "copied", "written" => ["plain:https://x/s/abc"]})
    )
  end

  it "falls back to plain text when the browser refuses the pending item" do
    expect(run("await copyLink(Promise.resolve('https://x/s/abc'), refusing, Item);")).to(
      eq({"outcome" => "copied", "written" => ["plain:https://x/s/abc"]})
    )
  end

  it "copies nothing when the link never came" do
    expect(run("await copyLink(Promise.reject(new Error('gone')), rich, Item);")).to(
      eq({"outcome" => "failed", "written" => []})
    )
  end
end
