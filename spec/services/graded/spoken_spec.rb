# frozen_string_literal: true

require "rails_helper"

RSpec.describe Graded::Spoken do
  def text(zh)
    line = Graded::Library::Line.new(zh:, names: {}, grammar: [])
    Graded::Library::Text.new(id: "x", level: "a1", topic: "", titles: {}, lines: [line], notes: [])
  end

  it "names the everyday word beside the full one" do
    expect(described_class.for(text("我在臺北車站。")).map { |entry| [entry.word, entry.others] })
      .to(eq([["臺北車站", %w[北車]]]))
  end

  it "takes the longest word and leaves the shorter one inside it alone" do
    words = described_class.for(text("上個星期我沒來。他星期日會來。")).map(&:word)

    expect(words).to(contain_exactly("上個星期", "星期日"))
  end

  it "offers nothing for a text without such words" do
    expect(described_class.for(text("他很高。"))).to(be_empty)
  end
end
