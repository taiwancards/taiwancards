# frozen_string_literal: true

require "rails_helper"

RSpec.describe Graded::Fit do
  let(:index) { {"我" => 0, "看" => 0, "書" => 0, "時候" => 1, "那" => 0, "颱風" => 4} }
  let(:novice) { Graded::Levels.find("novice1") }

  before { allow(Graded::Levels).to(receive(:index_of).and_wrap_original { |real, word| index.fetch(word) { real.call(word) } }) }

  it "places a text on the first level where no more than eight per cent of its words are new" do
    known = %w[我 看 書] * 8

    expect(described_class.new([*known, "颱風"]).level.id).to(eq("novice1"))
    expect(described_class.new([*known.first(9), "颱風"]).level.id).to(eq("b1"))
  end

  it "counts words, not punctuation or digits, and names the new ones once" do
    fit = described_class.new(%w[我 ， 看 3 颱風 颱風 。])

    expect(fit.new_share(novice)).to(eq(0.5))
    expect(fit.outside(novice)).to(eq(%w[颱風]))
  end

  it "takes an unlisted compound for as hard as its parts, and city names for known" do
    allow(Graded::Levels).to(receive(:index_of).and_call_original)

    expect(Graded::Levels.index_of("臺北")).to(eq(0))
    expect(Graded::Levels.index_of("那時候")).to(be < Graded::Levels.index_of("颱風"))
    expect(Graded::Levels.index_of("噍")).to(eq(Graded::Levels::UNLISTED))
  end
end
