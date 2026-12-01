# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::StrokeData do
  let(:dir) { Pathname(Dir.mktmpdir) }
  let(:path) { dir.join("graphics.txt") }

  before do
    path.write(
      [
        JSON.generate("character" => "一", "strokes" => ["M 0 0 Z"], "medians" => [[[0, 0]]]),
        JSON.generate("character" => "之", "strokes" => Array.new(4, "M 0 0 Z"), "medians" => Array.new(4, [[0, 0]])),
        JSON.generate("character" => "𥑮", "strokes" => Array.new(2, "M 0 0 Z"), "medians" => Array.new(2, [[0, 0]]))
      ].map { |line| "#{line}\n" }.join
    )
    stub_const("Huayu::StrokeData::PATH", path)
    described_class.reset!
  end

  after do
    described_class.reset!
    FileUtils.rm_rf(dir)
  end

  it "reads the Ministry of Education stroke-order file" do
    expect(Huayu::StrokeBuild::TARGET).to(eq("dictionaries/moe_strokes/graphics.txt"))
    expect(described_class::ATTRIBUTION).to(eq("教育部 國字標準字體筆順學習網"))
  end

  it "counts the strokes of the stored record" do
    expect(described_class.count("之")).to(eq(4))
    expect(described_class.count("一")).to(eq(1))
  end

  it "holds a character beyond the basic block and makes it writable" do
    expect(described_class).to(be_has("𥑮"))
    expect(described_class.count("𥑮")).to(eq(2))
    expect(Huayu::WritingTarget.writable?("𥑮")).to(be(true))
  end

  it "knows nothing of a character the file does not hold" do
    expect(described_class.count("乃")).to(be_nil)
    expect(described_class).not_to(be_has("乃"))
  end

  it "serves one line by its byte offset" do
    expect(JSON.parse(described_class.raw("之"))["character"]).to(eq("之"))
  end

  it "names its content with a version that survives a redeploy and follows a rebuild" do
    first = described_class.version
    FileUtils.touch(path, mtime: path.mtime + 60)
    described_class.reset!

    expect(described_class.version).to(match(/\A\h{8}\z/).and(eq(first)))

    path.write("#{JSON.generate("character" => "一", "strokes" => ["M 1 1 Z"], "medians" => [[[1, 1]]])}\n")
    described_class.reset!

    expect(described_class.version).not_to(eq(first))
  end

  it "has a placeholder version when the file is absent" do
    path.delete
    described_class.reset!

    expect(described_class.version).to(eq("0"))
  end
end
