# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::StrokeBuild do
  let(:source) { Pathname(Dir.mktmpdir) }
  let(:target) { source.join("out/graphics.txt") }
  let(:io) { StringIO.new }

  let(:stroke) do
    <<~XML
      <Stroke>
        <Outline><MoveTo x="0.0" y="0.0"/><LineTo flexible="false" x="2048.0" y="0.0"/></Outline>
        <Track><MoveTo x="0.0" y="0.0" size="130.0"/><MoveTo x="2048.0" y="0.0"/></Track>
      </Stroke>
    XML
  end

  after { FileUtils.rm_rf(source) }

  def place(char, strokes, name: format("%x.xml", char.ord))
    source
      .join(name)
      .write("<?xml version=\"1.0\" encoding=\"UTF-8\"?><Word unicode=\"#{char}\">#{stroke * strokes}</Word>")
  end

  def build = described_class.new(source:, target:, io:).call

  def lines = target.readlines(chomp: true)

  def characters = lines.map { |line| line[/\A\{"character":"(.+?)"/, 1] }

  it "reads the Ministry XML and list from their own directory, which the source audit demands" do
    expect(described_class::SOURCE).to(eq(AppData.reference_root.join("corpora/moe-strokes/xml")))
    expect(described_class::LIST).to(eq(AppData.reference_root.join("corpora/moe-strokes/characters.json")))
    expect(Huayu::SourceAudit::CORPORA).to(include("corpora/moe-strokes/xml", "corpora/moe-strokes/characters.json"))
  end

  it "writes every stroke the Ministry gives and indexes the line by character" do
    place("二", 3)

    result = build

    expect(result).to(eq(described_class::Result.new(written: 1, skipped: 0)))
    expect(characters).to(eq(["二"]))
    expect(JSON.parse(lines.first)["strokes"]).to(eq(Array.new(3, "M 0 900 L 1024 900 Z")))
  end

  it "writes a character outside the basic block and one 全字庫 does not know" do
    place("𥑮", 1)
    place("䠷", 1)

    build

    expect(characters).to(eq(%w[䠷 𥑮]))
  end

  it "skips a file not named by a code point and a file that does not parse, and goes on" do
    place("丁", 1, name: "4E01.xml")
    place("一", 1, name: "04e00.xml")
    source.join("4e09.xml").write("not xml")
    source.join("4e8c.xml").write("<Word/>")
    place("一", 1)

    result = build

    expect(result).to(eq(described_class::Result.new(written: 1, skipped: 4)))
    expect(io.string.lines.map { |line| line[/\Askipped (\S+):/, 1] }).to(
      contain_exactly("4E01.xml", "04e00.xml", "4e09.xml", "4e8c.xml")
    )
  end

  it "writes lines sorted by code point and replaces the file it wrote before" do
    place("人", 2)
    place("二", 2)
    place("一", 1)
    build
    source.join(format("%x.xml", "人".ord)).delete

    build

    expect(characters).to(eq(%w[一 二]))
    expect(target.dirname.children.map { |file| file.basename.to_s }).to(eq(["graphics.txt"]))
  end
end
