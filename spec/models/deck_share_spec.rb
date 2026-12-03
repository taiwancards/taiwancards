# frozen_string_literal: true

require "rails_helper"

RSpec.describe DeckShare do
  let(:owner) { create(:user) }
  let(:deck) { Collection.create!(kind: :manual, name: "Harbor", user: owner) }
  let(:group) { CollectionGroup.create!(user: owner, name: "Evening") }

  def legacy(expires_at:)
    described_class.create!(user: owner, kind: :deck, name: "Old", payload: Decks::Snapshot.of_deck(deck), expires_at:)
  end

  describe "#status" do
    it "is live while the deck or the group behind it exists" do
      expect(described_class.create!(user: owner, kind: :deck, name: "Harbor", collection: deck).status).to(eq(:live))
      expect(described_class.create!(user: owner, kind: :group, name: "Evening", collection_group: group).status).to(
        eq(:live)
      )
    end

    it "is removed once the deck behind it was deleted" do
      share = described_class.create!(user: owner, kind: :deck, name: "Harbor", collection: deck)
      deck.destroy!

      expect(share.reload.status).to(eq(:removed))
      expect(share).not_to(be_readable)
    end

    it "is revoked once revoked, even with the deck still there" do
      share = described_class.create!(user: owner, kind: :deck, name: "Harbor", collection: deck)
      share.revoke!

      expect(share.status).to(eq(:revoked))
    end

    it "is a snapshot for an old link until it expires" do
      expect(legacy(expires_at: 1.day.from_now).status).to(eq(:snapshot))
      expect(legacy(expires_at: 1.day.ago).status).to(eq(:expired))
    end
  end

  describe "#content" do
    it "reads a live link from the deck as it is now and an old link from its snapshot" do
      word = create(:lexeme, kind: :word, text: "雲橋")
      live = described_class.create!(user: owner, kind: :deck, name: "Harbor", collection: deck)
      old = legacy(expires_at: 1.day.from_now)
      deck.add_lexemes([word.id])

      expect(live.content["decks"].first["items"]).to(eq([%w[word 雲橋]]))
      expect(old.content["decks"].first["items"]).to(eq([]))
    end
  end

  describe "#taken_by!" do
    it "counts a person once and points at their newest copy" do
      share = described_class.create!(user: owner, kind: :deck, name: "Harbor", collection: deck)
      reader = create(:user)
      first = Collection.create!(kind: :manual, name: "Copy", user: reader)
      second = Collection.create!(kind: :manual, name: "Copy 2", user: reader)

      share.taken_by!(reader, first)
      share.taken_by!(reader, second)

      expect(share.reload.accepted_count).to(eq(1))
      expect(share.acceptances.sole).to(have_attributes(collection: second, collection_group: nil))
    end
  end

  it "lists the working links only" do
    live = described_class.create!(user: owner, kind: :deck, name: "Harbor", collection: deck)
    snapshot = legacy(expires_at: 1.day.from_now)
    legacy(expires_at: 1.day.ago)
    described_class.create!(user: owner, kind: :group, name: "Evening", collection_group: group).revoke!

    expect(described_class.listed).to(contain_exactly(live, snapshot))
  end
end
