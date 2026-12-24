# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CalligraphyCheck do
  let(:files) { calligraphy_fixture }

  def problems(seal: {}) = described_class.new(files, seal:).call

  def translated(text) = Locales::STORED.index_with(text)

  before { allow(Huayu::StrokeData).to(receive(:has?) { |char| char != "学" }) }

  it "finds nothing wrong with the published files" do
    allow(Huayu::StrokeData).to(receive(:has?).and_call_original) if Huayu::StrokeData.available?

    expect(described_class.new.call).to(be_empty)
  end

  it "refuses a key written twice in any published file" do
    paths = [*Huayu::Calligraphy::DATA.values, Huayu::Calligraphy::SEAL].select(&:exist?).map(&:path)

    expect(paths.filter_map { |path| described_class.duplicate_keys(path) }).to(be_empty)
    Tempfile.create("twice") do |file|
      file.write("{\"a\": 1, \"a\": 2}")
      file.close
      expect(described_class.duplicate_keys(Pathname(file.path))).to(include("duplicate key"))
    end
  end

  it "accepts a complete set of files" do
    files["scripts"]["scripts"][1]["models"].pop

    expect(problems).to(be_empty)
  end

  {
    "a missing language" => [
      -> (files) { files["materials"]["blocks"][0]["title"].delete("ja") },
      "languages are"
    ],
    "a blank text" => [-> (files) { files["path"]["steps"][0]["body"]["vi"] = "" }, "blank"],
    "a space at the edge" => [-> (files) { files["path"]["steps"][0]["body"]["vi"] = " a" }, "space at the edge"],
    "an unknown source" => [
      -> (files) { files["taiwan"]["blocks"][0]["sources"] = ["nobody"] },
      "sources: no nobody"
    ],
    "an unknown video" => [-> (files) { files["hand"]["brush"][0]["videos"] = ["lost"] }, "videos: no lost"],
    "an unknown term" => [-> (files) { files["materials"]["blocks"][0]["terms"] = ["墨"] }, "terms: no 墨"],
    "an unknown stroke name" => [-> (files) { files["strokes"]["strokes"][0]["guide"] = "橫橫" }, "guide: no 橫橫"],
    "an unknown font" => [-> (files) { files["scripts"]["scripts"][1]["font"] = "other" }, "font is \"other\""],
    "an unknown certainty" => [-> (files) { files["taiwan"]["blocks"][0]["certainty"] = "sure" }, "unknown certainty"],
    "one source where two are claimed" => [
      -> (files) { files["hand"]["pen"][0]["sources"] = ["plan_a"] },
      "two_sources with 1"
    ],
    "two sources of one origin for a stroke" => [
      -> (files) { files["sources"]["plan_c"]["origin"] = "A" },
      "sources of one origin"
    ],
    "a contrast with one side" => [
      -> (files) { files["materials"]["blocks"][1]["positions"].pop },
      "fewer than two positions"
    ],
    "a field left empty" => [-> (files) { files["taiwan"]["blocks"][0]["videos"] = [] }, "videos is empty"],
    "an example nobody can draw" => [
      -> (files) { files["structure"]["rules"][0]["examples"] << "学" },
      "学 has no stroke data"
    ],
    "a sheet nobody can print" => [
      -> (files) { files["strokes"]["strokes"][0]["blocks"][0]["sheet"] = "text=学&cell=70" },
      "学 has no stroke data"
    ],
    "台 for Taiwan" => [-> (files) { files["taiwan"]["places"][0]["city"] = "台北市" }, "臺 is written 台"],
    "a wrong name for the language" => [
      -> (files) { files["taiwan"]["blocks"][0]["body"]["ru"] = "Это путунхуа." },
      "says путунхуа"
    ],
    "a price" => [-> (files) { files["taiwan"]["blocks"][0]["body"]["en"] = "It costs NT$50." }, "names a price"],
    "a taken work without its file" => [-> (files) { files["works"][0].delete("file") }, "no file"],
    "a work nobody keeps" => [
      -> (files) { files["works"][0].merge!("holder" => nil, "institution" => nil) },
      "no holder or institution"
    ],
    "an unknown rank" => [-> (files) { files["videos"][0]["rank"] = "good" }, "unknown rank"],
    "a taken download without its file" => [
      -> (files) { files["downloads"][0]["files"][0].delete("file") },
      "no file"
    ],
    "a wrong video id" => [-> (files) { files["videos"][0]["video_id"] = "short" }, "no video id"]
  }.each do |name, (change, message)|
    it "reports #{name}" do
      files["scripts"]["scripts"][1]["models"].pop
      change.call(files)

      expect(problems).to(include(a_string_including(message)))
    end
  end

  it "reports a work a script page names but nobody collected" do
    expect(problems).to(eq(["scripts clerical: work: no gone"]))
  end

  it "reports a composed seal character outside the standard list" do
    expect(problems(seal: {"composed" => %w[牀 㐀]})).to(include(a_string_including("outside the standard list")))
  end
end
