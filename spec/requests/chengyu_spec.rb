# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Idioms" do
  before do
    create(
      :lexeme,
      kind: :collocation,
      text: "一毛不拔",
      meanings: {"en" => "stingy"},
      score: 100,
      data: {
        "chengyu" => true,
        "chengyu_kind" => "classic",
        "chengyu_tone" => "negative",
        "chengyu_source" => "《孟子．盡心上》",
        "chengyu_story" => "楊朱的貴己學說……",
        "chengyu_examples" => ["他就像隻鐵公雞，一毛不拔。"],
        "chengyu_synonyms" => ["愛財如命"],
        "tbcl_grade" => "6"
      }
    )
    create(
      :lexeme,
      kind: :collocation,
      text: "亂七八糟",
      meanings: {"en" => "a mess"},
      score: 900,
      data: {"chengyu" => true, "chengyu_kind" => "colloquial", "chengyu_tone" => "negative"}
    )

    create(:lexeme, kind: :word, text: "學校", meanings: {"en" => "school"}, score: 10)
  end

  it "lists idioms and leaves ordinary entries out" do
    get("/chengyu")
    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("一毛不拔"))
    expect(response.body).to(include("亂七八糟"))
    expect(response.body).not_to(include("學校"))
  end

  it "filters by kind" do
    get("/chengyu", params: {kind: "classic"})
    expect(response.body).to(include("一毛不拔"))
    expect(response.body).not_to(include("亂七八糟"))
  end

  it "filters by school grade and separates what is beyond the syllabus" do
    get("/chengyu", params: {grade: "6"})
    expect(response.body).to(include("一毛不拔"))
    expect(response.body).not_to(include("亂七八糟"))

    get("/chengyu", params: {grade: "advanced"})
    expect(response.body).to(include("亂七八糟"))
    expect(response.body).not_to(include("一毛不拔"))
  end

  it "filters by difficulty band" do
    get("/chengyu", params: {band: "easy"})
    expect(response.body).to(include("一毛不拔"))
    expect(response.body).not_to(include("亂七八糟"))
  end

  it "shows origin, examples and synonyms on the entry page" do
    get("/dict/#{CGI.escape("一毛不拔")}")
    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("《孟子．盡心上》"))
    expect(response.body).to(include(I18n.t("chengyu.examples")))
    expect(response.body).to(include("鐵"))
    expect(response.body).to(include("愛財如命"))
    expect(response.body).to(include("成語"))
  end

  it "folds the Mandarin story and drops the marks of the printed dictionary" do
    Lexeme.find_by!(text: "一毛不拔").tap do |idiom|
      idiom.data["chengyu_gloss"] = "比喻極為吝嗇。＃語本《孟子．盡心上》。\n△「愛財如命」"
      idiom.data["chengyu_source"] = "＃《孟子．盡心上》*1*\n※&25cd1.jpg;《列子》"
      idiom.data["chengyu_category"] = "用在「吝嗇小氣」的表述上。＆用在「吝嗇小氣」的表述上。"
      idiom.save!
    end

    get("/dict/#{CGI.escape("一毛不拔")}")

    page = response.parsed_body
    fold = page.css("details").find { |node| node.text.include?(I18n.t("chengyu.mandarin_text")) }
    expect(fold["open"]).to(be_nil)
    expect(fold.css("p").map(&:text)).to(
      eq(["比喻極為吝嗇。語本《孟子．盡心上》。", "楊朱的貴己學說……", "用在「吝嗇小氣」的表述上。"])
    )
    expect(page.text).to(include("《孟子．盡心上》；\u{25CD1}《列子》"))
  end
end
