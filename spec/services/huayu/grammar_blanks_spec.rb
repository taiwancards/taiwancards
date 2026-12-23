# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::GrammarBlanks do
  def blanks_for(head, examples)
    rows = examples.map { |zh, segments| instance_double(Huayu::GrammarLessons::Example, zh:, segments:) }
    lesson = instance_double(Huayu::GrammarLessons::Lesson, head:, examples: rows)
    card = create(:lexeme, kind: :grammar, text: "語法 #{head}", data: {"grammar_slug" => "point", "head" => head})
    allow(Huayu::GrammarLessons).to(receive(:find).with("point").and_return(lesson))

    described_class.new.call
    card.reload.data["blanks"]
  end

  it "keeps a head that is a segment of its own and drops one inside a dictionary word" do
    create(:lexeme, kind: :word, text: "比較")

    blanks = blanks_for(
      "比",
      {"我比你高。" => %w[我 比 你 高 。], "河水比較乾淨" => %w[河水 比較 乾淨]}
    )

    expect(blanks).to(eq(%w[我比你高。]))
  end

  it "keeps a head inside a segment the dictionary does not list as a word" do
    create(:lexeme, kind: :collocation, text: "孩子們")
    create(:lexeme, kind: :word, text: "他們")

    blanks = blanks_for(
      "們",
      {"孩子們在玩。" => %w[孩子們 在 玩 。], "他們在玩。" => %w[他們 在 玩 。]}
    )

    expect(blanks).to(eq(%w[孩子們在玩。]))
  end

  it "keeps a head made of whole segments and drops one that cuts a word in two" do
    create(:lexeme, kind: :word, text: "有的")

    blanks = blanks_for(
      "的話",
      {"太貴的話，別買。" => %w[太 貴 的 話 別 買], "有的話我想看" => %w[有的 話 我 想 看]}
    )

    expect(blanks).to(eq(%w[太貴的話，別買。]))
  end

  it "drops a head that repeats, one that is absent and a sentence with no segments" do
    blanks = blanks_for(
      "會",
      {"你會不會？" => %w[你 會 不 會], "你好。" => %w[你 好], "我會。" => []}
    )

    expect(blanks).to(eq([]))
  end

  it "writes a card only when its sentences change" do
    blanks_for("比", {"我比你高。" => %w[我 比 你 高 。]})

    expect(described_class.new.call).to(have_attributes(cards: 1, sentences: 1, changed: 0))
  end
end
