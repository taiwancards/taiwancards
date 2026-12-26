# frozen_string_literal: true

require "rails_helper"

RSpec.describe Graded::Audit do
  it "keeps every text on its level, translated, with a note for every word above it" do
    expect(described_class.new.call.reject(&:clean?).map(&:to_s)).to(eq([]))
  end

  it "flags a grammar tag that names no lesson" do
    line = Graded::Library::Line.new(zh: "我", names: {}, grammar: %w[shi no-such-point])
    text = Graded::Library::Text.new(id: "x", level: "a1", topic: "", titles: {}, lines: [line], notes: [])

    expect(described_class.new.send(:grammar, text)).to(eq(["unknown grammar no-such-point"]))
  end
end
