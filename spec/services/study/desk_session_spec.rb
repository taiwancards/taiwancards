# frozen_string_literal: true

require "rails_helper"

RSpec.describe Study::CardSet do
  let(:user) { create(:user) }
  let(:collection) { Collection.create!(user:, kind: :manual, name: "Song") }

  def add(text)
    lexeme = create(:lexeme, kind: :word, text:, meanings: {"en" => text})
    collection.collection_items.create!(lexeme:, position: collection.collection_items.count)
    lexeme
  end

  before do
    Current.user = user
    3.times { |i| add("詞#{i}") }
  end

  after { Current.reset }

  it "still serves deck items that were activated but never actually studied" do
    collection.lexemes.each { |lexeme| Lexemes::Activator.new.call(lexeme) }

    tokens = described_class.new.sitting(mode: "desk", collection:)

    expect(tokens).not_to(be_empty)
  end

  it "treats an item as fresh until it has been reviewed at least once" do
    lexeme = collection.lexemes.first
    Lexemes::Activator.new.call(lexeme)

    tokens = described_class.new.sitting(mode: "desk", collection:)
    ids = tokens.map { |token| token.split(":").first.to_i }

    expect(ids).to(include(lexeme.id))
  end

  it "drops an item from the fresh pool once it carries a real review state" do
    lexeme = collection.lexemes.first
    Lexemes::Activator.new.call(lexeme)
    LexemeMemory.owned_by(user).where(lexeme:).update_all(state: LexemeMemory.states[:review], due_at: 5.days.from_now)

    tokens = described_class.new.sitting(mode: "desk", collection:)
    ids = tokens.map { |token| token.split(":").first.to_i }.uniq

    expect(ids).not_to(include(lexeme.id))
  end

  it "runs everything again in redo mode, however well it is known" do
    collection.lexemes.each do |lexeme|
      Lexemes::Activator.new.call(lexeme)
      LexemeMemory
        .owned_by(user)
        .where(lexeme:)
        .update_all(state: LexemeMemory.states[:review], due_at: 30.days.from_now)
    end

    picker = described_class.new
    tokens = picker.tokens(picker.select(mode: "redo", collection:))
    ids = tokens.map { |token| token.split(":").first.to_i }.uniq

    expect(ids).to(match_array(collection.lexemes.pluck(:id)))
  end

  describe "what a deck drills" do
    let(:deck) { Collection.create!(user:, kind: :manual, name: "Weather") }
    let(:sky) { create(:lexeme, kind: :character, text: "天") }
    let(:air) { create(:lexeme, kind: :character, text: "氣") }
    let(:rain) { create(:lexeme, kind: :character, text: "雨") }
    let(:snow) { create(:lexeme, kind: :character, text: "雪") }

    def word(text, characters)
      create(:lexeme, kind: :word, text:).tap do |parent|
        characters.each_with_index { |child, index| LexemeLink.create!(parent:, child:, position: index) }
      end
    end

    def parse(tokens) = tokens.map { |token| token.split(":") }.map { |id, facet| [id.to_i, facet] }

    def picker(size: 12)
      described_class.new(
        settings: instance_double(Study::Preferences, session_size: size, learn_ahead_minutes: 20)
      )
    end

    it "drills only the deck's own cards, recognition and recall, when it was never configured" do
      weather = word("天氣", [sky, air])
      deck.add_lexemes([weather.id])

      cards = parse(picker.sitting(mode: "desk", collection: deck))

      expect(cards.map(&:first).uniq).to(eq([weather.id]))
      expect(cards.map(&:last)).to(contain_exactly("recognition", "production"))
    end

    it "adds the characters of the words in the words-and-characters scope, without recall on them" do
      weather = word("天氣", [sky, air])
      deck.update!(settings: {"scope" => "cards_and_characters"})
      deck.add_lexemes([weather.id])

      cards = parse(picker.sitting(mode: "desk", collection: deck))

      expect(cards.map(&:first).uniq).to(contain_exactly(weather.id, sky.id, air.id))
      expect(cards.select { |id, _| id == sky.id }.map(&:last)).to(eq(%w[recognition]))
    end

    it "leaves a ready-made list as it was: four skills and the characters of its words" do
      weather = word("天氣", [sky, air])
      list = Collection.create!(kind: :tocfl, name: "Ready-made")
      list.add_lexemes([weather.id])

      ready = picker
      cards = parse(ready.tokens(ready.select(mode: "collection", collection: list)))

      expect(cards.map(&:first).uniq).to(contain_exactly(weather.id, sky.id, air.id))
      expect(cards.select { |id, _| id == weather.id }.map(&:last)).to(include("recognition", "production", "reading"))
    end

    it "keeps the old component characters in sessions that belong to no deck" do
      weather = word("天氣", [sky, air])

      cards = parse(picker.tokens([weather.id]))

      expect(cards.map(&:first).uniq).to(include(sky.id, air.id))
    end

    it "moves on to the next characters once the first ones are learned in the characters scope" do
      deck.update!(settings: {"scope" => "characters"})
      deck.add_lexemes([word("天氣", [sky, air]).id, word("雨雪", [rain, snow]).id])

      first = parse(picker(size: 2).sitting(mode: "desk", collection: deck)).map(&:first).uniq
      LexemeMemory
        .owned_by(user)
        .where(lexeme_id: first)
        .update_all(state: LexemeMemory.states[:review], due_at: 5.days.from_now)
      second = parse(picker(size: 2).sitting(mode: "desk", collection: deck)).map(&:first).uniq

      expect(first).to(contain_exactly(sky.id, air.id))
      expect(second).to(contain_exactly(rain.id, snow.id))
    end

    it "brings back a character that falls due in the characters scope" do
      deck.update!(settings: {"scope" => "characters"})
      deck.add_lexemes([word("天氣", [sky, air]).id])
      picker.sitting(mode: "desk", collection: deck)
      LexemeMemory
        .owned_by(user)
        .where(lexeme: sky)
        .update_all(state: LexemeMemory.states[:review], due_at: 1.minute.ago)
      LexemeMemory
        .owned_by(user)
        .where(lexeme: air)
        .update_all(state: LexemeMemory.states[:review], due_at: 5.days.from_now)

      ids = parse(picker.sitting(mode: "desk", collection: deck)).map(&:first).uniq

      expect(ids).to(eq([sky.id]))
    end
  end
end
