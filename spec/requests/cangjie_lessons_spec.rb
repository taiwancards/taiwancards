# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Cangjie course", :no_auth do
  def page(path)
    get(path)
    Nokogiri::HTML(response.body)
  end

  def lesson(slug) = page("/en/cangjie/lessons/#{slug}")
  def embedded(html) = JSON.parse(html.at_css("#cangjie-data").text)

  it "lists every lesson under its stage and starts with the first" do
    html = page("/en/cangjie/lessons")
    slugs = html.css("[data-cangjie-progress-target='card']").pluck("data-slug")

    expect(slugs).to(match_array(Huayu::CangjieLessons.all.map(&:slug)))
    expect(html.css("[data-cangjie-progress-target='stage']").size).to(eq(Huayu::CangjieLessons.by_stage.size))
    expect(html.at_css("[data-cangjie-progress-target='resume']")["href"]).to(
      eq("/en/cangjie/lessons/#{Huayu::CangjieLessons.all.first.slug}")
    )
  end

  it "opens a lesson from each key that has one" do
    caps = page("/en/cangjie/lessons").css("a[data-cangjie-progress-target='cap']").pluck("data-slug")

    expect(caps).to(match_array(Huayu::CangjieLessons.all.select(&:letter?).map(&:slug)))
  end

  it "answers every lesson with one keyboard, and one bench for the quiz" do
    Huayu::CangjieLessons.all.each do |row|
      html = lesson(row.slug)

      expect(response).to(have_http_status(:ok), row.slug)
      expect(html.css("[data-cangjie-pad-target='pad']").size).to(eq(1), row.slug)
      expect(html.css("[data-cangjie-tasks-mode-value='quiz']").size).to(eq(row.quiz.any? ? 1 : 0), row.slug)
    end
  end

  it "names a rule only from the lesson that teaches it" do
    get("/en/cangjie/lessons/m")
    early = embedded(Nokogiri::HTML(response.body))["chars"]["石"]
    get("/en/cangjie/lessons/complete")
    later = embedded(Nokogiri::HTML(response.body))["chars"].values.filter_map { |entry| entry["rule"] }

    expect(early.keys).to(include("codes"))
    expect(early.keys).not_to(include("rule"))
    expect(later).to(include("scissors", "fewest", "bend"))
  end

  it "marks head and body only from the lesson that teaches the cut" do
    get("/en/cangjie/lessons/order")
    early = embedded(Nokogiri::HTML(response.body))["chars"].values.flat_map { |entry| entry["parts"].to_a }
    get("/en/cangjie/lessons/head-body")
    later = embedded(Nokogiri::HTML(response.body))["chars"].values.flat_map { |entry| entry["parts"].to_a }

    expect(early).to(be_present.and(all(satisfy { |part| !part.key?("role") })))
    expect(later).to(all(satisfy { |part| part.key?("role") }))
  end

  it "embeds the characters a lesson types and nothing beyond them" do
    row = Huayu::CangjieLessons.find("n")

    expect(embedded(lesson("n"))["chars"].keys).to(match_array(Huayu::CangjieLessons.characters_in(row)))
  end

  it "never asks for a text field" do
    expect(lesson("n").css("main input, main textarea, main [contenteditable]")).to(be_empty)
  end

  it "marks the keys that are not taught yet" do
    untaught = lesson("n").css(".cj-pad [data-untaught]").pluck("data-key")
    taught = Huayu::CangjieLessons.find("n").taught.chars

    expect(untaught).to(match_array(Huayu::Cangjie::KEYS.keys - taught))
  end

  it "offers a button only for shape examples that can be typed" do
    buttons = lesson("n").css("[data-action='cangjie-shapes#open']").map { |node| node.text.strip }
    row = Huayu::CangjieLessons.find("n")

    expect(buttons).to(be_present)
    expect(buttons).to(all(satisfy { |char| row.teaches?(Huayu::CangjieLessons.code_of(char)) }))
  end

  it "closes the device lesson with a button instead of a quiz" do
    html = lesson("setup")

    expect(html.css("[data-cangjie-progress-target='finish']").size).to(eq(1))
    expect(html.css("[data-cangjie-devices-target='device'][data-open]").size).to(eq(1))
  end

  it "builds the ladder from bands of fifty" do
    bands = lesson("novice").css("[data-cangjie-ladder-target='band']")

    expect(bands.size).to(eq((Huayu::CangjieLessons.top.size / 50.0).ceil))
  end

  it "links the course to the free trainer, whose field keeps the system keyboard away" do
    expect(page("/en/cangjie/lessons").at_css("a[href='/en/cangjie']")).to(be_present)
    expect(page("/en/cangjie").at_css("textarea")["inputmode"]).to(eq("none"))
  end

  context("with a form that Japan writes differently") do
    let(:row) { Huayu::CangjieLessons.all.find { |item| item.quiz.any? { |task| task["kind"] == "type" } } }
    let(:char) { row.quiz.find { |task| task["kind"] == "type" }["char"] }

    before do
      entry = Huayu::CangjieLessons.chars[char].merge(
        "japan" => {"jp" => "会", "note" => "台湾の〘會〙は屋根の下です。"}
      )
      allow(Huayu::CangjieLessons).to(receive(:chars).and_return(Huayu::CangjieLessons.chars.merge(char => entry)))
    end

    it "compares the two forms in the Japanese edition before anything is typed" do
      html = page("/ja/cangjie/lessons/#{row.slug}")
      note = html.at_css("[data-cangjie-tasks-mode-value='quiz'] .cj-japan [data-char='#{char}']")

      expect(note.at_css("[lang='ja']").text).to(eq("会"))
      expect(note.at_css("[lang='zh-TW']").text).to(eq("會"))
      expect(note.text).to(include(I18n.t("cangjie_lessons.tasks.japan", locale: :ja)))
      expect(embedded(html).dig("chars", char, "japan", "jp")).to(eq("会"))
      expect(response.body).not_to(match(/[〘〙]/))
    end

    it "keeps it out of every other edition" do
      (Locales::ALL - %w[ja]).each do |code|
        html = page("/#{code}/cangjie/lessons/#{row.slug}")

        expect(html.css(".cj-japan")).to(be_empty, code)
        expect(embedded(html).dig("chars", char)).not_to(have_key("japan"), code)
        expect(embedded(html)["labels"]).not_to(have_key("japan"), code)
      end
    end
  end

  it "answers 404 for a slug it does not teach" do
    get("/en/cangjie/lessons/nope")

    expect(response).to(have_http_status(:not_found))
  end
end
