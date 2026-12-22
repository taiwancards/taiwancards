# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::TaiwanNames do
  it "keeps the forms people write in their names, not the first entry of a simplified-to-traditional table" do
    counts = described_class.characters.to_h { |character| [character.text, character.count] }

    expect(counts).to(include("傑", "杰", "台", "采", "于"))
    expect(counts.fetch("郁")).to(be > counts.fetch("鬱", 0))
    expect(counts.fetch("峰")).to(be > counts.fetch("峯"))
    expect(counts.fetch("岳")).to(be > counts.fetch("嶽"))
  end
end
