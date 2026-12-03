# frozen_string_literal: true

require "rails_helper"

RSpec.describe Collections::StudyUnits do
  let(:user) { create(:user) }
  let(:deck) { Collection.create!(user:, kind: :manual, name: "Units") }

  let!(:sky) { create(:lexeme, kind: :character, text: "天") }
  let!(:air) { create(:lexeme, kind: :character, text: "氣") }
  let!(:rain) { create(:lexeme, kind: :character, text: "雨") }
  let!(:weather) { compose(create(:lexeme, kind: :word, text: "天氣"), [sky, air]) }
  let!(:rainy) { compose(create(:lexeme, kind: :word, text: "雨天"), [rain, sky]) }

  def compose(parent, children)
    children.each_with_index { |child, index| LexemeLink.create!(parent:, child:, position: index) }
    parent
  end

  def units(scope) = described_class.new(deck, scope:)

  it "gives exactly the deck's cards in the cards scope" do
    deck.add_lexemes([weather.id, rain.id, rainy.id])

    expect(units("cards").ids).to(eq([weather.id, rain.id, rainy.id]))
  end

  it "puts each word's characters right after it, at their first appearance only" do
    deck.add_lexemes([weather.id, rainy.id])

    expect(units("cards_and_characters").ids).to(eq([weather.id, sky.id, air.id, rainy.id, rain.id]))
  end

  it "keeps a deck character where the deck has it and does not repeat it as a component" do
    deck.add_lexemes([rain.id, weather.id, rainy.id])

    expect(units("cards_and_characters").ids).to(eq([rain.id, weather.id, sky.id, air.id, rainy.id]))
  end

  it "drops the words but keeps the deck's own characters in the characters scope" do
    deck.add_lexemes([weather.id, rain.id, rainy.id])

    expect(units("characters").ids).to(eq([sky.id, air.id, rain.id]))
  end

  it "stops at the cap" do
    deck.add_lexemes([weather.id, rainy.id])
    stub_const("#{described_class}::CAP", 2)

    expect(units("characters").ids).to(eq([sky.id, air.id]))
  end

  it "windows and counts the resolved units, not the deck rows" do
    deck.add_lexemes([weather.id, rainy.id])
    resolved = units("cards_and_characters")

    expect(resolved.count).to(eq(5))
    expect(resolved.window(offset: 2, limit: 2)).to(eq([air.id, rainy.id]))
  end

  it "reads the scope the deck stores" do
    deck.update!(settings: {"scope" => "characters"})
    deck.add_lexemes([weather.id])

    expect(deck.study_units.ids).to(eq([sky.id, air.id]))
  end

  it "knows whether a deck has anything to take characters from" do
    deck.add_lexemes([rain.id])
    expect(units("cards")).not_to(be_derivable)

    deck.add_lexemes([weather.id])
    expect(units("cards")).to(be_derivable)
  end
end
