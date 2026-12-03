# frozen_string_literal: true

require "rails_helper"

RSpec.describe Decks::Preview do
  let(:owner) { create(:user) }
  let(:open_words) { Array.new(14) { create(:lexeme) } }
  let(:hidden) { create(:lexeme, restricted: true) }
  let(:payload) do
    deck = Collection.create!(kind: :manual, name: "Harbor", user: owner)
    deck.add_lexemes([hidden.id] + open_words.map(&:id))
    Decks::Snapshot.of_deck(deck)
  end

  it "shows a guest the first cards and how many more there are, without restricted ones" do
    result = described_class.new(nil).call(payload)

    expect(result.cards).to(eq(14))
    expect(result.sample).to(eq(open_words.first(described_class::SAMPLE)))
    expect(result.more).to(eq(2))
    expect(result.coverage).not_to(be_overlapping)
  end

  it "counts restricted cards for a reader allowed to see them" do
    result = described_class.new(create(:user, restricted_content: true)).call(payload)

    expect(result.cards).to(eq(15))
    expect(result.sample.first).to(eq(hidden))
  end
end
