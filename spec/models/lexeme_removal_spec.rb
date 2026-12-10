# frozen_string_literal: true

require "rails_helper"

RSpec.describe Lexeme do
  let(:user) { create(:user) }
  let(:word) { described_class.create!(kind: :word, text: "相片兒") }
  let(:deck) { Collection.create!(kind: :manual, name: "Mine", user:) }

  before do
    memory = LexemeMemory.create!(lexeme: word, user:, facet: :recognition, activated_at: Time.current)
    LexemeReview.create!(
      lexeme: word,
      lexeme_memory: memory,
      user:,
      facet: :recognition,
      rating: 3,
      reviewed_at: Time.current
    )
    deck.add_lexemes([word.id])
    PronunciationRecording.create!(
      user:,
      lexeme: word,
      text: word.text,
      syllable_keys: [],
      syllables: [],
      expected: [],
      audio: "x",
      rejected_indices: []
    )
  end

  it "leaves nothing of a removed word in the learner's cards, history or decks" do
    word.destroy!

    expect(LexemeMemory.where(user:)).to(be_empty)
    expect(LexemeReview.where(user:)).to(be_empty)
    expect(deck.collection_items).to(be_empty)
    expect(deck.reload.items_count).to(eq(0))
    expect(PronunciationRecording.where(user:)).to(be_empty)
  end

  it "takes the word out of a shared snapshot of a deck that no longer exists" do
    shared = DeckShare.create!(
      user:,
      kind: :deck,
      name: "Mine",
      cards_count: 2,
      payload: {"v" => 1, "decks" => [{"name" => "Mine", "items" => [["word", "相片兒"], ["word", "照片"]]}]}
    )

    word.destroy!

    expect(shared.reload.payload["decks"].first["items"]).to(eq([["word", "照片"]]))
    expect(shared.cards_count).to(eq(1))
  end
end
