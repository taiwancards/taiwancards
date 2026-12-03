# frozen_string_literal: true

require "rails_helper"

RSpec.describe Decks::Snapshot do
  let(:owner) { create(:user) }
  let(:recipient) { create(:user) }
  let!(:word) { create(:lexeme, kind: :word, text: "天氣") }

  def deck(settings)
    Collection.create!(kind: :manual, name: "Weather", user: owner, settings:).tap { |row| row.add_lexemes([word.id]) }
  end

  def round_trip(payload) = Decks::Restore.new(recipient).call(payload).decks.first

  it "carries the scope, the skills and the examples switch across" do
    original = deck({"facets" => %w[recognition writing], "scope" => "characters", "examples" => false})

    payload = described_class.of_deck(original)
    copy = round_trip(payload)

    expect(payload["decks"].first).to(
      include("facets" => %w[recognition writing], "scope" => "characters", "examples" => false)
    )
    expect(copy.settings).to(eq(original.settings))
  end

  it "restores an untouched deck with the defaults" do
    copy = round_trip(described_class.of_deck(deck({})))

    expect(copy.settings).to(eq({}))
  end

  it "keeps the decks of a group and the cards of each deck in their order" do
    other = create(:lexeme, kind: :word, text: "雲橋")
    first = Collection.create!(kind: :manual, name: "First", user: owner).tap { |row|
      row.add_lexemes([other.id, word.id])
    }
    second = deck({})
    group = CollectionGroup.create!(user: owner, name: "Evening")
    group.add_collections([second.id, first.id])

    payload = described_class.of_group(group)

    expect(payload["group"]).to(eq("Evening"))
    expect(payload["decks"].map { |entry| [entry["name"], entry["items"]] }).to(
      eq([["Weather", [%w[word 天氣]]], ["First", [%w[word 雲橋], %w[word 天氣]]]])
    )
  end

  it "falls back to the defaults for values it does not know or that are missing" do
    payload = {
      "decks" => [{"name" => "Old", "facets" => %w[recognition], "scope" => "nonsense", "items" => [%w[word 天氣]]}]
    }

    copy = round_trip(payload)

    expect(copy.study_settings.scope).to(eq("cards"))
    expect(copy.study_settings).to(be_examples)
    expect(copy.study_facets).to(eq(%w[recognition]))
  end
end
