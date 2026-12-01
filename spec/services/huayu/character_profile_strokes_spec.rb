# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CharacterProfile do
  let(:character) { Lexeme.create!(kind: :character, text: "社", data: {"strokes" => 6}) }
  let(:profile) { described_class.new(character, user: nil) }

  it "takes the stroke count from the stroke-order file first" do
    allow(Huayu::StrokeData).to(receive(:count).with("社").and_return(7))
    allow(Huayu::CnsStrokes).to(receive(:count).with("社").and_return(8))

    expect(profile.strokes).to(eq(7))
  end

  it "falls back to 全字庫 and then to the stored count" do
    allow(Huayu::StrokeData).to(receive(:count).and_return(nil))
    allow(Huayu::CnsStrokes).to(receive(:count).and_return(8))
    expect(profile.strokes).to(eq(8))

    allow(Huayu::CnsStrokes).to(receive(:count).and_return(nil))
    expect(described_class.new(character, user: nil).strokes).to(eq(6))
  end

  it "names the dictionary count when it differs from the animation" do
    allow(Huayu::StrokeData).to(receive(:count).with("社").and_return(7))
    allow(Huayu::CnsStrokes).to(receive(:count).with("社").and_return(8))

    expect(profile.indexed_strokes).to(eq(8))
  end

  it "names no dictionary count when the two agree" do
    allow(Huayu::StrokeData).to(receive(:count).with("社").and_return(8))
    allow(Huayu::CnsStrokes).to(receive(:count).with("社").and_return(8))

    expect(profile.indexed_strokes).to(be_nil)
  end

  it "names no dictionary count for a character the stroke-order file does not hold" do
    allow(Huayu::StrokeData).to(receive(:count).with("社").and_return(nil))
    allow(Huayu::CnsStrokes).to(receive(:count).with("社").and_return(8))

    expect(profile.indexed_strokes).to(be_nil)
  end
end
