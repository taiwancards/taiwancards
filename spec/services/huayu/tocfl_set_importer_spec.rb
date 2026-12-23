# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::TocflSetImporter do
  let(:workspace) { Pathname(Dir.mktmpdir) }
  let(:kit) { workspace.join("kit") }
  let(:targets) do
    {
      bundles: workspace.join("data/bundles"),
      media: workspace.join("media"),
      index: workspace.join("data/tocfl_sets.json"),
      speaking: workspace.join("data/tocfl_speaking.json")
    }
  end

  let(:importer) { described_class.new(kit:, **targets) }

  after { FileUtils.rm_rf(workspace) }

  def unit(id, numbers, clips: nil, transcript: nil)
    items = numbers.each_with_index.map do |n, index|
      {
        "n" => n,
        "local" => index + 1,
        "stem" => {"text" => nil, "image" => "img/#{id}-#{index + 1}.webp"},
        "options" => %w[A B].map { |letter| {"k" => letter, "text" => nil, "image" => nil} }
      }
    end

    group = {"id" => id, "context" => {"text" => nil, "image" => nil}, "items" => items}
    clips ? group.merge("clips" => clips, "transcript" => transcript) : group
  end

  def place(slug, groups, key, audio: nil, kind: "tocfl_bank.json", type: "gaps", skill: "reading")
    folder = kit.join("bundles", slug)
    folder.join("img").mkpath
    images = groups.flat_map { |group| group["items"].map { |item| item.dig("stem", "image") } }
    images.each { |path| folder.join(path).write(path) }
    bundle = {
      "v" => 1,
      "slug" => slug,
      "band" => "A",
      "set" => 1,
      "skill" => skill,
      "count" => key.size,
      "audio" => audio,
      "parts" => [{"id" => 1, "title" => "選詞填空", "groups" => groups}],
      "key" => key,
      "image_sizes" => images.index_with { [10, 10] }
    }
    folder.join("bundle.json").write(JSON.generate(bundle))
    row = {"slug" => slug, "band" => "A", "skill" => skill, "type" => type, "title" => "選詞填空", "set" => 1}
    rows = kit.join(kind).exist? ? JSON.parse(kit.join(kind).read)["sets"] : []
    kit.join(kind).write(JSON.generate("sets" => rows + [row.merge("count" => key.size, "answers" => key)]))
  end

  before do
    kit.join("media/real-clips").mkpath
    kit.join("media/bank-speaking").mkpath
    kit.join("media/real-clips/Q1.mp3").write("sound")
    kit.join("media/bank-speaking/N_3_1_1.mp3").write("voice")
    kit.join("bundles/bank-speaking/img").mkpath
    kit.join("bundles/bank-speaking/img/N1.webp").write("picture")
    task = {
      "id" => "N1",
      "image" => "img/N1.webp",
      "samples" => [{"score" => 3, "clip" => "N_3_1_1.mp3", "comment" => "好"}]
    }
    kit.join("tocfl_speaking.json").write(JSON.generate("slug" => "bank-speaking", "tasks" => [task]))
    place(
      "bank-a-reading-gaps-1",
      [unit("Q1", [1, 2]), unit("Q00005800", [3, 4]), unit("Q3", [5])],
      {"1" => "A", "2" => "B", "3" => "A", "4" => "A", "5" => "B"}
    )
    place(
      "real-a-listening-picture-1",
      [unit("Q1", [1], clips: ["Q1.mp3"])],
      {"1" => "A"},
      audio: "real-clips",
      kind: "tocfl_released.json",
      type: "picture",
      skill: "listening"
    )
  end

  it "places the sets, their sound, the index and the speaking tasks" do
    importer.call

    rows = JSON.parse(targets[:index].read)["sets"].index_by { |row| row["slug"] }
    expect(rows["real-a-listening-picture-1"]).to(
      include("kind" => "real", "type" => "picture", "skill" => "listening", "audio" => "real-clips", "count" => 1)
    )
    expect(rows["bank-a-reading-gaps-1"]).to(include("kind" => "bank", "title" => "選詞填空"))
    expect(targets[:media].join("real-clips/Q1.mp3").read).to(eq("sound"))
    expect(targets[:media].join("bank-speaking/N_3_1_1.mp3")).to(be_file)
    expect(targets[:bundles].join("speaking/img/N1.webp")).to(be_file)
    expect(targets[:bundles].join("speaking/bundle.json")).not_to(exist)
    expect(JSON.parse(targets[:speaking].read)["tasks"].size).to(eq(1))
  end

  it "leaves out a withdrawn unit and numbers the rest without a gap" do
    importer.call

    folder = targets[:bundles].join("bank-a-reading-gaps-1")
    bundle = JSON.parse(folder.join("bundle.json").read)
    groups = bundle["parts"].first["groups"]
    expect(groups.pluck("id")).to(eq(%w[Q1 Q3]))
    expect(groups.flat_map { |group| group["items"].pluck("n") }).to(eq([1, 2, 3]))
    expect(bundle).to(include("count" => 3, "key" => {"1" => "A", "2" => "B", "3" => "B"}))
    expect(folder.join("img").children.map { |file| file.basename.to_s }).to(
      contain_exactly("Q1-1.webp", "Q1-2.webp", "Q3-1.webp")
    )
    row = JSON.parse(targets[:index].read)["sets"].find { |entry| entry["slug"] == "bank-a-reading-gaps-1" }
    expect(row).to(include("count" => 3, "answers" => bundle["key"]))
  end

  it "takes away what an earlier import brought and the new kit no longer has, and nothing else" do
    importer.call
    mock = targets[:bundles].join("a-set1-reading/bundle.json")
    mock.dirname.mkpath
    mock.write("{}")
    stale = targets[:bundles].join("bank-a-reading-gaps-9/bundle.json")
    stale.dirname.mkpath
    stale.write("{}")
    old_clip = targets[:media].join("real-clips/Q9.mp3")
    old_clip.write("old")
    mock_clip = targets[:media].join("mock_BandA_mp3_en/001.mp3")
    mock_clip.dirname.mkpath
    mock_clip.write("mock")

    importer.call

    expect(stale.dirname).not_to(exist)
    expect(old_clip).not_to(exist)
    expect(mock).to(be_file)
    expect(mock_clip).to(be_file)
  end

  it "writes the same bytes when it runs again" do
    importer.call
    before = targets[:index].read
    importer.call
    expect(targets[:index].read).to(eq(before))
  end

  it "refuses a kit with a missing clip, a differing key or a transcript the committee never published" do
    kit.join("media/real-clips/Q1.mp3").delete
    expect { importer.call }.to(raise_error(described_class::Broken, /Q1\.mp3/))
    expect(targets[:index]).not_to(exist)

    kit.join("media/real-clips/Q1.mp3").write("sound")
    file = kit.join("bundles/real-a-listening-picture-1/bundle.json")
    bundle = JSON.parse(file.read)
    bundle["parts"][0]["groups"][0]["transcript"] = "聽起來是這樣"
    file.write(JSON.generate(bundle.merge("key" => {"1" => "B"})))
    expect { importer.call }.to(raise_error(described_class::Broken, /key.*transcript/m))
  end
end
