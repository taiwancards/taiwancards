# frozen_string_literal: true

require "rails_helper"

RSpec.describe Decks::Sharing do
  let(:owner) { create(:user) }

  def deck(name) = Collection.create!(kind: :manual, name:, user: owner)

  it "keeps one live link per deck" do
    source = deck("Harbor")

    first = described_class.publish_deck(source, user: owner)
    second = described_class.publish_deck(source, user: owner)

    expect(second).to(eq(first))
    expect(first).to(have_attributes(collection: source, kind: "deck", payload: {}, expires_at: nil))
  end

  it "keeps one live link per group" do
    group = CollectionGroup.create!(user: owner, name: "Evening")

    expect(described_class.publish_group(group, user: owner)).to(eq(described_class.publish_group(group, user: owner)))
  end

  it "makes a new link once the last one was revoked" do
    source = deck("Harbor")
    old = described_class.publish_deck(source, user: owner)
    old.revoke!

    fresh = described_class.publish_deck(source, user: owner)

    expect(fresh).not_to(eq(old))
    expect(fresh.token).not_to(eq(old.token))
  end

  it "hands back the link another request made a moment earlier" do
    source = deck("Harbor")
    winner = DeckShare.create!(user: owner, kind: :deck, name: "Harbor", collection: source)
    allow(DeckShare).to(receive(:current_for).and_return(nil, winner))

    expect(described_class.publish_deck(source, user: owner)).to(eq(winner))
  end

  it "refreshes the name the link remembers" do
    source = deck("Harbor")
    share = described_class.publish_deck(source, user: owner)
    source.update!(name: "Harbor Lights")

    described_class.publish_deck(source, user: owner)

    expect(share.reload.name).to(eq("Harbor Lights"))
  end

  it "has no cap on how many decks one person shares" do
    links = Array.new(3) { |index| described_class.publish_deck(deck("Deck #{index}"), user: owner) }

    expect(links.map { |link| link.reload.status }).to(all(eq(:live)))
  end
end
