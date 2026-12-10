# frozen_string_literal: true

require "rails_helper"

RSpec.describe Lexemes::Removal do
  let(:owner) { create(:user) }
  let(:connection) { ActiveRecord::Base.connection.raw_connection }

  def share(payload)
    DeckShare.create!(user: owner, kind: :group, name: "Shared", payload:, cards_count: 3, decks_count: 2)
  end

  it "takes a removed word out of every shared snapshot and recounts its cards" do
    shared = share(
      {
        "v" => 1,
        "group" => "Mine",
        "decks" => [
          {"name" => "One", "items" => [["word", "照片"], ["word", "相片兒"]]},
          {"name" => "Two", "items" => [["word", "相片兒"], ["character", "相"]]}
        ]
      }
    )

    described_class.tidy(connection, decks: [], entries: [["word", "相片兒"]])

    expect(shared.reload.payload["decks"].map { |deck| deck["items"] }).to(
      eq([[["word", "照片"]], [["character", "相"]]])
    )
    expect(shared.payload["decks"].map { |deck| deck["name"] }).to(eq(%w[One Two]))
    expect(shared.cards_count).to(eq(2))
  end

  it "leaves a snapshot alone when the removed word is not in it, or only shares its text under another kind" do
    payload = {"v" => 1, "decks" => [{"name" => "One", "items" => [["character", "相片兒"]]}]}
    shared = share(payload)

    described_class.tidy(connection, decks: [], entries: [["word", "相片兒"]])

    expect(shared.reload.payload).to(eq(payload))
    expect(shared.cards_count).to(eq(3))
  end

  it "recounts the decks it is given" do
    deck = Collection.create!(kind: :manual, name: "Mine", user: owner)
    deck.update_column(:items_count, 7)

    described_class.tidy(connection, decks: [deck.id], entries: [])

    expect(deck.reload.items_count).to(eq(0))
  end

  it "keeps a snapshot entry whose word was only given a new id" do
    payload = {"v" => 1, "decks" => [{"name" => "One", "items" => [["word", "雲橋"]]}]}
    shared = share(payload)
    Lexeme.create!(kind: :word, text: "雲橋")

    described_class.tidy(connection, decks: [], entries: [["word", "雲橋"]])

    expect(shared.reload.payload).to(eq(payload))
  end
end
