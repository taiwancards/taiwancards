# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::StrokeConversion do
  let(:stroke) do
    {
      "outline" => [
        {"type" => "M", "x" => 2048, "y" => 0},
        {"type" => "L", "x" => 0, "y" => 2048},
        {"type" => "Q", "begin" => {"x" => 1024, "y" => 1024}, "end" => {"x" => 2048, "y" => 2048}}
      ],
      "track" => [{"x" => 0, "y" => 0, "size" => 95}, {"x" => 100, "y" => 0}]
    }
  end

  it "scales to the 1024 grid and flips the vertical axis around the 900 baseline" do
    result = described_class.new.call("一", [stroke])

    expect(result).to(
      eq(
        "character" => "一",
        "strokes" => ["M 1024 900 L 0 -124 Q 512 388 1024 -124 Z"],
        "medians" => [[[0, 900], [50, 900]]]
      )
    )
  end

  it "fills a long straight track with points no further apart than the step" do
    long = stroke.merge("track" => [{"x" => 0, "y" => 0}, {"x" => 2048, "y" => 0}])

    expect(described_class.new.call("一", [long])["medians"]).to(eq([(0..16).map { |index| [index * 64, 900] }]))
  end

  it "rounds fractional source coordinates to whole grid units" do
    half = stroke.merge(
      "outline" => [{"type" => "M", "x" => 616.5, "y" => 915.5}],
      "track" => [{"x" => 616.5, "y" => 915.5}]
    )

    result = described_class.new.call("一", [half])

    expect(result["strokes"]).to(eq(["M 308 442 Z"]))
    expect(result["medians"]).to(eq([[[308, 442]]]))
  end

  it "writes a cubic segment with both control points" do
    cubic = {
      "type" => "C",
      "begin" => {"x" => 0, "y" => 0},
      "mid" => {"x" => 1024, "y" => 0},
      "end" => {"x" => 2048, "y" => 0}
    }
    result = described_class.new.call("一", [stroke.merge("outline" => [{"type" => "M", "x" => 0, "y" => 0}, cubic])])

    expect(result["strokes"]).to(eq(["M 0 900 C 0 900 512 900 1024 900 Z"]))
  end

  it "closes each subpath when an outline holds several" do
    double = stroke.merge(
      "outline" => [
        {"type" => "M", "x" => 0, "y" => 0},
        {"type" => "L", "x" => 2048, "y" => 0},
        {"type" => "M", "x" => 0, "y" => 2048},
        {"type" => "L", "x" => 2048, "y" => 2048}
      ]
    )

    expect(described_class.new.call("一", [double])["strokes"]).to(eq(["M 0 900 L 1024 900 Z M 0 -124 L 1024 -124 Z"]))
  end

  it "keeps every stroke in the order the source gives" do
    strokes = [0, 2048, 1024].map { |x| stroke.merge("track" => [{"x" => x, "y" => 0}]) }

    expect(described_class.new.call("一", strokes)["medians"]).to(eq([[[0, 900]], [[1024, 900]], [[512, 900]]]))
  end

  it "refuses an outline command it does not know" do
    odd = stroke.merge("outline" => [{"type" => "A", "x" => 0, "y" => 0}])

    expect { described_class.new.call("一", [odd]) }.to(raise_error(ArgumentError))
  end

  it "puts the character key first so the byte index can find the line" do
    expect(JSON.generate(described_class.new.call("一", [stroke]))).to(start_with("{\"character\":\"一\""))
  end
end
