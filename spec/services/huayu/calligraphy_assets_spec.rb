# frozen_string_literal: true

require "rails_helper"
require "open3"

RSpec.describe Huayu::CalligraphyAssets do
  let(:workspace) { Pathname(Dir.mktmpdir) }
  let(:served) { workspace.join("served") }

  after { workspace.rmtree }

  def picture(name, width, height)
    path = workspace.join(name)
    Open3.capture2e("vips", "black", path.to_s, width.to_s, height.to_s)
    path
  end

  def document(name) = workspace.join(name).tap { |path| path.write("%PDF-1.7") }

  def build(*rows)
    manifest = workspace.join("manifest.json")
    manifest.write(rows.to_json)
    described_class.new(sources: described_class.read(manifest), directory: served).call
  end

  it "reduces a large picture and keeps the untouched source beside it" do
    source = picture("large.png", 3200, 800)

    row = build({id: "large", path: source}).fetch("large")

    expect(row).to(include("width" => 1600, "height" => 400, "changes" => %w[reduced]))
    expect(row["file"]).to(match(/\Alarge-\h{8}\.webp\z/))
    expect(served.join(row["original"]).binread).to(eq(source.binread))
  end

  it "serves a small picture, a whole picture and a document exactly as taken" do
    small = picture("small.jpg", 300, 200)
    whole = picture("whole.png", 3200, 800)
    file = document("plan.pdf")

    rows = build({id: "small", path: small}, {id: "whole", path: whole, whole: true}, {id: "plan", path: file})

    expect(rows["small"]).to(include("width" => 300, "height" => 200))
    expect(rows["plan"]["bytes"]).to(eq(file.size))
    {"small" => small, "whole" => whole, "plan" => file}.each do |id, path|
      expect(rows[id]).not_to(have_key("original"))
      expect(served.join(rows[id]["file"]).binread).to(eq(path.binread))
    end
  end

  it "cuts the part asked for without enlarging it" do
    row = build({id: "part", path: picture("large.png", 3200, 800), crop: [100, 50, 400, 300]}).fetch("part")

    expect(row).to(include("width" => 400, "height" => 300, "changes" => %w[cropped]))
    expect(row).to(have_key("original"))
  end

  it "drops only its own files that the manifest no longer names" do
    build({id: "old", path: document("old.pdf")})
    served.join("folder").mkpath
    strangers = [served.join("notes.txt"), served.join("folder/old-1a2b3c4d.pdf"), workspace.join("old-1a2b3c4d.pdf")]
    strangers.each { |path| path.write("kept") }
    build({id: "new", path: document("new.pdf")})

    expect(served.glob("*.pdf").map { |file| file.basename.to_s }).to(contain_exactly(start_with("new-")))
    expect(strangers).to(all(exist))
  end

  it "refuses a manifest it cannot serve" do
    large = picture("large.png", 3200, 800)
    wrong = {
      "listed twice" => [{id: "a", path: large}, {id: "a", path: large}],
      "no file" => [{id: "a", path: workspace.join("gone.png")}],
      "leaves the picture" => [{id: "a", path: large, crop: [3000, 0, 400, 300]}],
      "not cropped" => [{id: "a", path: large, crop: [0, 0, 4, 4], whole: true}]
    }

    wrong.each { |words, rows| expect { build(*rows) }.to(raise_error(described_class::Refused, /#{words}/)) }
  end
end
