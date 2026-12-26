# frozen_string_literal: true

require "rails_helper"

RSpec.describe Graded::Shelf do
  let(:user) { create(:user) }

  def know(kind, count)
    lexemes = Array.new(count) { |index| create(:lexeme, kind:, text: "#{kind}-#{index}") }
    rows = lexemes.map do |lexeme|
      {
        user_id: user.id,
        lexeme_id: lexeme.id,
        facet: LexemeMemory.facets[:recognition],
        state: LexemeMemory.states[:review]
      }
    end

    LexemeMemory.insert_all!(rows)
  end

  it "starts a beginner on the first level" do
    expect(described_class.new(user).level.id).to(eq(Graded::Library.levels.first))
  end

  it "follows the stated level" do
    user.update!(level: "4")

    expect(described_class.new(user).level.id).to(eq("b1"))
  end

  it "moves past the stated level once as many words as the next one holds are known" do
    allow(Graded::Levels).to(receive(:find).and_wrap_original { |real, id|
      real.call(id)&.with(words: id == "a1" ? 3 : 10_000)
    })
    know(:word, 3)

    expect(described_class.new(user).level.id).to(eq("a1"))
  end

  it "gives the share of the words of a text already known" do
    text = Graded::Library.texts("taiwan").first
    word = text.words.first
    lexeme = create(:lexeme, kind: :word, text: word)
    LexemeMemory.create!(user:, lexeme:, facet: :recognition, state: :review)

    expect(described_class.new(user).known_percent(text)).to(eq((100.0 / text.words.size).round))
  end

  it "suggests the first unread text and moves on past a finished level" do
    level = Graded::Library.levels.first
    Graded::Library.texts(level).each { |text| GradedCompletion.record(user:, text_id: text.id) }

    upcoming = described_class.new(user).next_text

    expect(upcoming).to(eq(Graded::Library.texts(Graded::Library.levels.second).first))
  end

  it "counts a read text of the series there and not in its level" do
    text = Graded::Library.texts("taiwan").first
    GradedCompletion.record(user:, text_id: text.id)
    shelf = described_class.new(user)

    expect([shelf.progress("taiwan").read, shelf.progress("taiwan").total]).to(eq([1, 33]))
    expect(shelf.progress(text.level)).not_to(be_started)
  end

  it "counts read texts per level" do
    level = Graded::Library.levels.first
    GradedCompletion.record(user:, text_id: Graded::Library.texts(level).first.id)

    progress = described_class.new(user).progress(level)

    expect([progress.read, progress.total]).to(eq([1, Graded::Library.texts(level).size]))
  end
end
