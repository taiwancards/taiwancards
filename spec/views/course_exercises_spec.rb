# frozen_string_literal: true

require "rails_helper"

RSpec.describe "course/_exercises" do
  def exercise(kind, **fields)
    Huayu::CourseLessons::Exercise.new(
      kind:,
      zh: fields[:zh],
      gloss: fields.fetch(:gloss, {"en" => "Prompt"}),
      options: fields.fetch(:options, []),
      answer: fields.fetch(:answer, 0),
      chunks: fields.fetch(:chunks, []),
      order: fields.fetch(:order, []),
      pairs: fields.fetch(:pairs, []),
      extras: fields.fetch(:extras, [])
    )
  end

  let(:order) do
    exercise(
      "order",
      gloss: {"en" => "An-an, are you from Taichung too?"},
      chunks: %w[安安 妳 也 是 臺中 人 嗎],
      extras: %w[進 呢],
      order: [4, 8, 0, 6, 3, 1, 7, 2, 5]
    )
  end

  let(:choices) do
    {
      "meaning" => exercise("meaning", zh: "珍奶", options: [{"en" => "bubble tea"}, {"en" => "coffee"}], answer: 0),
      "word" => exercise("word", options: %w[咖啡 珍奶], answer: 1),
      "reading" => exercise("reading", zh: "ㄓㄣ ㄋㄞˇ", options: %w[珍奶 咖啡], answer: 0),
      "cloze" => exercise("cloze", zh: "你是安安＿＿？", options: %w[呢 嗎], answer: 1),
      "reply" => exercise("reply", zh: "你好！", options: %w[你好！ 再見！], answer: 0),
      "situation" => exercise("situation", options: %w[不會！ 謝謝！], answer: 0),
      "street" => exercise("street", zh: "星期", options: %w[禮拜 週末], answer: 0)
    }
  end

  let(:pair) do
    exercise("pair", pairs: [{"zh" => "茶", "en" => "tea"}, {"zh" => "水", "en" => "water"}], order: [1, 0])
  end

  let(:page) do
    html = ApplicationController.render(
      partial: "course/exercises",
      locals: {exercises: [order, *choices.values, pair]}
    )
    Nokogiri::HTML(html)
  end

  def task(kind) = page.at_css("[data-course-task-kind-value='#{kind}']")

  it "shows the chunks and both extras as tiles, in the stored order" do
    tiles = task("order").css("[data-course-task-target='chunk']")

    expect(tiles.map { |tile| tile.text.strip }).to(eq(%w[臺中 呢 安安 嗎 是 妳 進 也 人]))
    expect(tiles.map { |tile| tile["lang"] }.uniq).to(eq(["zh-TW"]))
  end

  it "gives the order task its sentence to check against and a hidden correct sentence to reveal" do
    solution = task("order").at_css("[data-course-task-target='solution']")

    expect(JSON.parse(task("order")["data-course-task-chunks-value"])).to(eq(%w[安安 妳 也 是 臺中 人 嗎]))
    expect(solution.text.strip).to(eq("安安妳也是臺中人嗎"))
    expect(solution["lang"]).to(eq("zh-TW"))
    expect(solution).to(have_attribute("hidden"))
  end

  it "tells every choice task which option is right so a wrong pick can reveal it" do
    choices.each do |kind, exercise|
      node = task(kind)
      options = node.css("[data-course-task-target='option']")

      expect(node["data-course-task-answer-value"]).to(eq(exercise.answer.to_s))
      expect(options.map { |option| option["data-slot"] }).to(eq(%w[0 1]))
      expect(node).not_to(have_attribute("data-course-task-chunks-value"))
      expect(node.at_css("[data-course-task-target='solution']")).to(be_nil)
    end
  end

  it "lets every pair be joined, the right column shuffled" do
    node = task("pair")

    expect(node.css("[data-course-task-target='left']").map { |button| button["data-slot"] }).to(eq(%w[0 1]))
    expect(node.css("[data-course-task-target='right']").map { |button| button["data-slot"] }).to(eq(%w[1 0]))
  end

  it "gives every tap target 44 pixels on a phone" do
    buttons = page.css("button")

    expect(buttons).to(all(satisfy { |button| button["class"].to_s.split.include?("min-h-11") }))
  end
end
