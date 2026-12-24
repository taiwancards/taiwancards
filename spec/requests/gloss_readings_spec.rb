# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Readings inside meanings" do
  let(:meanings) { {"en" => "long; (zhǎng) to grow"} }
  let(:readings) { [{"zhuyin" => "ㄔㄤˊ", "pinyin" => "cháng"}, {"zhuyin" => "ㄓㄤˇ", "pinyin" => "zhǎng"}] }
  let!(:word) {
    create(:lexeme, kind: :word, text: "長", readings: readings.first, data: {"readings" => readings}, meanings:)
  }

  def expect_both_spellings(html)
    note = Nokogiri::HTML5.fragment(html).at_css(".gloss-note")

    expect(note.at_css(".gloss-zhuyin").text).to(eq("ㄓㄤˇ"))
    expect(note.at_css(".gloss-pinyin").text).to(eq("zhǎng"))
  end

  it "gives the dictionary entry, the search and a deck both spellings" do
    deck = Collection.create!(kind: :manual, name: "Long", user: current_user)
    deck.add_lexemes([word.id])

    [
      dict_entry_path(text: "長"),
      search_path(q: "長"),
      my_desk_path(deck)
    ].each do |path|
      get(path)
      expect_both_spellings(response.body)
    end
  end

  it "cuts a long meaning before a bracket it would leave open" do
    word.update!(meanings: {"en" => "long, tall, of great length or height; (zhǎng) to grow"})

    expect(ApplicationController.helpers.short_meaning(word, 45)).to(eq("long, tall, of great length or height..."))
  end

  it "gives a drill both spellings" do
    create(:lexeme, kind: :character, text: "長", readings: readings.first, data: {"readings" => readings}, meanings:)
    clip = Struct.new(:scope, :id, :head_ms).new("char", "1", 0)
    allow(Huayu::MoeAudio).to(receive(:for).and_return(clip))

    drill = Huayu::ToneDrill.new
    item = drill.send(:candidates).fetch(2).first

    expect_both_spellings(drill.send(:shown, item)[:meaning])
  end
end
