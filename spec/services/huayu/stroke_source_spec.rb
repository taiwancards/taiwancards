# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::StrokeSource do
  def word(*strokes) = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><Word unicode=\"丁\" version=\"1.0\" x=\"1024\">#{strokes.join}</Word>"

  def stroke(outline, track = "<MoveTo x=\"1\" y=\"2\" size=\"135.0\"/>")
    "<Stroke><Outline>#{outline}</Outline><Track>#{track}</Track></Stroke>"
  end

  it "reads every outline element in document order and ignores flexible" do
    outline = <<~XML
      <MoveTo x="961.0" y="467.0"/>
      <LineTo flexible="false" x="705.0" y="497.0"/>
      <QuadTo flexible="true" x1="651.0" y1="504.0" x2="596.5" y2="513.5"/>
      <CubicTo x1="1" y1="2" x2="3" y2="4" x3="5" y3="6"/>
      <MoveTo x="10" y="20"/>
      <LineTo x="30" y="40"/>
    XML

    expect(described_class.call(word(stroke(outline))).first["outline"]).to(
      eq(
        [
          {"type" => "M", "x" => 961.0, "y" => 467.0},
          {"type" => "L", "x" => 705.0, "y" => 497.0},
          {"type" => "Q", "begin" => {"x" => 651.0, "y" => 504.0}, "end" => {"x" => 596.5, "y" => 513.5}},
          {
            "type" => "C",
            "begin" => {"x" => 1.0, "y" => 2.0},
            "mid" => {"x" => 3.0, "y" => 4.0},
            "end" => {"x" => 5.0, "y" => 6.0}
          },
          {"type" => "M", "x" => 10.0, "y" => 20.0},
          {"type" => "L", "x" => 30.0, "y" => 40.0}
        ]
      )
    )
  end

  it "reads the track points without their size, stroke by stroke" do
    first = stroke("<MoveTo x=\"0\" y=\"0\"/>", "<MoveTo x=\"1\" y=\"2\" size=\"135.0\"/><MoveTo x=\"3\" y=\"4\"/>")
    second = stroke("<MoveTo x=\"0\" y=\"0\"/>", "<MoveTo x=\"5\" y=\"6\"/>")

    expect(described_class.call(word(first, second)).map { |strokes| strokes["track"] }).to(
      eq([[{"x" => 1.0, "y" => 2.0}, {"x" => 3.0, "y" => 4.0}], [{"x" => 5.0, "y" => 6.0}]])
    )
  end

  it "takes every element of a track as a point, whatever its name, as the Ministry player does" do
    lined = stroke("<MoveTo x=\"0\" y=\"0\"/>", "<MoveTo x=\"916\" y=\"1206\"/><LineTo x=\"900\" y=\"1460\"/>")

    expect(described_class.call(word(lined)).first["track"]).to(
      eq([{"x" => 916.0, "y" => 1206.0}, {"x" => 900.0, "y" => 1460.0}])
    )
  end

  it "refuses an outline element it does not know" do
    expect { described_class.call(word(stroke("<MoveTo x=\"0\" y=\"0\"/><ArcTo x=\"1\" y=\"1\"/>"))) }.to(
      raise_error(ArgumentError, /ArcTo/)
    )
  end

  it "refuses a character with no stroke" do
    expect { described_class.call(word) }.to(raise_error(ArgumentError, /no stroke/))
  end

  it "refuses a stroke with an empty outline or an empty track" do
    expect { described_class.call(word(stroke(""))) }.to(raise_error(ArgumentError, /empty Outline/))
    expect { described_class.call(word(stroke("<MoveTo x=\"0\" y=\"0\"/>", ""))) }.to(
      raise_error(ArgumentError, /empty Track/)
    )
  end

  it "refuses a point without a coordinate and text that is not XML" do
    expect { described_class.call(word(stroke("<MoveTo x=\"0\"/>"))) }.to(raise_error(ArgumentError, /no y/))
    expect { described_class.call("<Word><Stroke>") }.to(raise_error(Nokogiri::XML::SyntaxError))
  end
end
