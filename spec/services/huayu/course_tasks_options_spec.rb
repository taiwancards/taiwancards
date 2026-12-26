# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CourseTasks do
  def word(zh, en, zhuyin, ru: en)
    {
      "zh" => zh,
      "pos" => "v.",
      "tier" => "list",
      "en" => en,
      "ru" => ru,
      "zhuyin" => zhuyin
    }
  end

  let(:answer) { word("加", "to add; plus", "ㄐㄧㄚ", ru: "добавлять") }
  let(:confusers) do
    [
      word("加值", "to top up", "ㄐㄧㄚ ㄓˊ"),
      word("增加", "to increase", "ㄗㄥ ㄐㄧㄚ"),
      word("添", "Plus", "ㄊㄧㄢ"),
      word("放", "to put", "ㄈㄤˋ", ru: "класть; Добавлять")
    ]
  end

  let(:homophone) { word("家", "home", "ㄐㄧㄚ") }
  let(:clean) {
    [
      word("買", "to buy", "ㄇㄞˇ"),
      word("賣", "to sell", "ㄇㄞˋ"),
      word("看", "to look", "ㄎㄢˋ"),
      word("聽", "to listen", "ㄊㄧㄥ")
    ]
  }
  let(:lesson) do
    {
      "slug" => "adding",
      "number" => 1,
      "text" => {"lines" => []},
      "usage" => [],
      "tasks" => [],
      "vocabulary" => [answer, *confusers, homophone, *clean]
    }
  end

  let(:builder) { described_class.new([lesson], segment: -> (text) { text.chars }, extras: {}) }

  def wrong_options(kind, seed)
    task = builder.send(:build_word_task, kind, answer.merge("lesson" => 1), lesson, Random.new(seed))
    options = task["options"].each_with_index.reject { |_, index| index == task["answer"] }.map(&:first)
    options.map { |option| option.is_a?(Hash) ? option["en"] : option }
  end

  it "never offers a word that holds the answer, sits inside it or shares a translation in any language" do
    banned = confusers.pluck("zh") + confusers.pluck("en")
    %w[meaning word reading].product((1..25).to_a).each do |kind, seed|
      expect(wrong_options(kind, seed) & banned).to(be_empty, "#{kind} #{seed}")
    end
  end

  it "keeps a word that reads the same out of a reading task only" do
    expect((1..25).flat_map { |seed| wrong_options("reading", seed) }).not_to(include("家"))
    expect((1..25).flat_map { |seed| wrong_options("word", seed) }).to(include("家"))
  end
end
