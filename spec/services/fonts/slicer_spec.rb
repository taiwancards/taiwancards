# frozen_string_literal: true

require "rails_helper"

RSpec.describe Fonts::Slicer do
  subject(:slicer) { described_class.new(instance_double(Fonts::Toolbox)) }

  it "puts the most frequent characters and the pinned ranges in the core and the rest in slices" do
    create(:lexeme, :character, text: "好", data: {"freq_rank" => 2})
    create(:lexeme, :character, text: "我", data: {"freq_rank" => 1})
    create(:lexeme, text: "麒麟")
    stub_const("#{described_class}::CORE_SIZE", 2)

    core, slices = slicer.plan

    expect(core).to(include("我".ord, "好".ord, "臺".ord, "ㄅ".ord, "A".ord))
    expect(core).not_to(include("麒".ord, "麟".ord))
    expect(slices.flatten).to(contain_exactly("麒".ord, "麟".ord))
  end

  it "puts the characters that pages show first and the rest by code point" do
    create(:lexeme, :character, text: "好", data: {"freq_rank" => 1})
    create(:lexeme, :character, text: "一", data: {"freq_rank" => 5000})
    create(:lexeme, :character, text: "丹", data: {"freq_rank" => 900})
    create(:lexeme, text: "麒麟")
    stub_const("#{described_class}::CORE_SIZE", 1)

    core, slices = described_class.new(instance_double(Fonts::Toolbox), slice_size: 1, leading: ["丹"]).plan

    expect(core).to(include("丹".ord))
    expect(slices).to(eq([["一".ord], ["好".ord], ["麒".ord], ["麟".ord]]))
  end

  it "numbers the slices so that their names sort in order" do
    toolbox = instance_double(Fonts::Toolbox, coverage: (0x4E00..0x4E64).to_a)
    allow(toolbox).to(receive(:subset) { |_source, points, target, **| target.binwrite(points.join) })

    Dir.mktmpdir do |directory|
      names = described_class
        .new(toolbox)
        .slice(
          source: "font.ttf",
          plan: [[0x4E00], (0x4E01..0x4E64).map { |point| [point] }],
          prefix: "f",
          directory: Pathname(directory)
        )
        .map { |path, _points| path.basename.to_s }

      expect(names.drop(1)).to(eq(names.drop(1).sort))
      expect(names.second).to(start_with("f-001-"))
    end
  end

  it "declares a face whose unicode range joins neighboring code points" do
    css = slicer.face(
      family: "Taipei Sans TC",
      weight: 700,
      source: "/fonts/taipei-sans-700-01-1a2b3c4d.woff2",
      points: [0x4E00, 0x4E01, 0x4E02, 0x4E09]
    )

    expect(css).to(include("font-family: 'Taipei Sans TC';", "font-weight: 700;", "font-display: swap;"))
    expect(css).to(include("src: url(\"/fonts/taipei-sans-700-01-1a2b3c4d.woff2\")"))
    expect(css).to(include("unicode-range: U+4E00-4E02, U+4E09;"))
  end

  it "leaves zhuyin out of a font that is told to borrow it" do
    toolbox = instance_double(Fonts::Toolbox, coverage: ["好", "ㄅ", "ˊ"].map(&:ord))
    allow(toolbox).to(receive(:subset) { |_source, _points, target, **| target.binwrite("face") })

    Dir.mktmpdir do |directory|
      faces = described_class
        .new(toolbox, zhuyin: false)
        .slice(
          source: "font.ttf",
          plan: [["好", "ㄅ", "ˊ"].map(&:ord), []],
          prefix: "f",
          directory: Pathname(directory)
        )

      expect(faces.map(&:last)).to(eq([["好".ord]]))
    end
  end
end
