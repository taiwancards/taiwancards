# frozen_string_literal: true

require "rails_helper"

RSpec.describe Scans::Terms do
  before do
    create(:lexeme, kind: :word, text: "溫泉", meanings: {"en" => "hot spring"})
    create(:lexeme, kind: :word, text: "旅館", meanings: {"en" => "hotel"})
    %w[湯 屋 請].each { |char| create(:lexeme, kind: :character, text: char, meanings: {"en" => char}) }
  end

  it "counts known words, every character, unknown tokens and runs of single characters with an example line" do
    terms = described_class.new.call("溫泉旅館湯屋\n\n請㵘，湯屋 Tel 02\n溫泉")

    expect(terms["words"]).to(eq("溫泉" => 2, "旅館" => 1))
    expect(terms["characters"]).to(
      eq("溫" => 2, "泉" => 2, "旅" => 1, "館" => 1, "湯" => 2, "屋" => 2, "請" => 1, "㵘" => 1)
    )
    expect(terms["unknown"]).to(eq("㵘" => {"count" => 1, "example" => "請㵘"}))
    expect(terms["runs"]).to(
      eq(
        "湯屋" => {"count" => 2, "example" => "溫泉旅館湯屋"},
        "請㵘" => {"count" => 1, "example" => "請㵘"}
      )
    )
  end

  it "breaks a run at punctuation, at a space and at a longer word" do
    terms = described_class.new.call("湯，屋 湯溫泉屋")

    expect(terms["runs"]).to(eq({}))
  end

  it "keeps each example to the clause it occurred in, and short" do
    long = "#{"溫泉" * 40}湯屋#{"旅館" * 40}"
    terms = described_class.new.call("請洽櫃檯（湯屋）。#{long}")

    expect(terms["runs"]["湯屋"]["example"]).to(eq("湯屋"))
    terms = described_class.new.call(long)
    example = terms["runs"]["湯屋"]["example"]
    expect(example.length).to(eq(described_class::EXAMPLE))
    expect(example).to(include("湯屋"))
  end

  it "returns empty lists for an empty text" do
    expect(described_class.new.call(nil)).to(eq("words" => {}, "characters" => {}, "unknown" => {}, "runs" => {}))
  end
end
