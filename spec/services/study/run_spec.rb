# frozen_string_literal: true

require "rails_helper"

RSpec.describe Study::Run do
  let(:user) { create(:user) }
  let(:deck) { Collection.create!(user:, kind: :manual, name: "Run", settings: {"scope" => "characters"}) }
  let(:characters) { Array.new(4) { |index| create(:lexeme, kind: :character, text: "字一二三"[index]) } }

  before do
    Current.user = user
    words = characters.each_slice(2).map.with_index do |pair, index|
      create(:lexeme, kind: :word, text: "詞#{index}").tap do |parent|
        pair.each_with_index { |child, position| LexemeLink.create!(parent:, child:, position:) }
      end
    end

    deck.add_lexemes(words.map(&:id))
  end

  after { Current.reset }

  def ids(run) = run.queue.map { |token| token.split(":").first.to_i }.uniq

  it "resumes a whole-deck run over the same characters it started with" do
    run = described_class.start(mode: "collection", collection: deck)

    expect(ids(described_class.resume(run.state))).to(match_array(characters.map(&:id)))
  end

  it "windows and continues over the characters, not over the deck rows" do
    stub_const("Study::CardSet::SITTING_CAP", 3)

    first = described_class.start(mode: "collection", collection: deck)
    second = described_class.start(mode: "collection", collection: deck, offset: first.next_offset)

    expect(first).to(be_more)
    expect(ids(described_class.resume(first.state)).size).to(eq(3))
    expect(ids(described_class.resume(second.state)).size).to(eq(1))
    expect(second).not_to(be_more)
  end

  it "remembers that the deck shows no examples" do
    deck.update!(settings: deck.settings.merge("examples" => false))

    expect(described_class.resume(described_class.start(mode: "desk", collection: deck).state)).not_to(be_examples)
    expect(described_class.resume(described_class.start(mode: "daily").state)).to(be_examples)
  end

  it "does not add component characters to a desk run on resume" do
    deck.update!(settings: {})

    run = described_class.resume(described_class.start(mode: "desk", collection: deck).state)

    expect(ids(run)).to(match_array(deck.ordered_lexeme_ids))
  end
end
