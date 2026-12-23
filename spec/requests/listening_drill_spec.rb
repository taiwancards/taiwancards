# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Listening drill" do
  def seed!(text, reading)
    zhuyin = Huayu::Zhuyin.from_pinyin(reading)
    create(
      :lexeme,
      kind: text.length > 1 ? :word : :character,
      text:,
      readings: {"pinyin" => reading, "zhuyin" => zhuyin},
      meanings: {"en" => "gloss"}
    )
  end

  def items = JSON.parse(node["data-listening-drill-items-value"])

  def node = Nokogiri::HTML(response.body).at("[data-controller='listening-drill']")

  def curate!(tones: {}, sounds: {})
    allow(Huayu::ListeningDrill::DATA).to(receive(:value).and_return({"tones" => tones, "sounds" => sounds}))
  end

  before do
    allow(Huayu::MoeAudio).to(receive(:for)) do |text, **|
      Huayu::MoeAudio::Clip.new(scope: "words", id: "000100011", head_ms: 900, zhuyin: nil, pinyin: text)
    end
  end

  it "opens on the set suggested for the edition and lets the reader change it" do
    {"en" => "sibilants", "ru" => "aspiration", "vi" => "t14", "de" => "t23", "id" => "t23", "ja" => "aspiration"}.each { |
        locale,
        set
      |
      expect(Huayu::ListeningDrill.order(locale).first).to(eq(set))
    }

    get(practice_listening_path)

    links = Nokogiri::HTML(response.body).css("main nav a[href*='set=']")
    expect(links.size).to(eq(Huayu::ListeningDrill::SETS.size))
    expect(links.find { |link| link["aria-current"] }["href"]).to(end_with("set=sibilants"))
  end

  it "answers a written third-third word with second-third and says why" do
    curate!(tones: {"3-3" => ["手錶"]})
    seed!("手錶", "shǒu biǎo")

    get(practice_listening_path(set: "tones"))

    item = items.sole
    expect(item["contrast"]).to(eq("2-3"))
    expect(item["options"][item["answer"]]["main"]).to(eq("2 + 3"))
    expect(item["options"].pluck("main")).not_to(include("3 + 3"))
    expect(item["zhuyin"]).to(eq("ㄕㄡˊ ㄅㄧㄠˇ"))
    changed = item["options"].reject { |option| option["main"].start_with?("2") }
    expect(changed.pluck("why")).to(all(eq(I18n.t("listening_drill.why.third"))))
  end

  it "offers two tones in a contrast set and the two words in a sound set" do
    curate!(tones: {"2-1" => ["時間"]}, sounds: {"sibilants" => {"ㄐ-ㄓ" => [%w[叫 照]]}})
    seed!("時間", "shí jiān")
    seed!("叫", "jiào")
    seed!("照", "zhào")

    get(practice_listening_path(set: "t23"))
    expect(items.sole["options"].pluck("main")).to(eq(["2 + 1", "3 + 1"]))

    get(practice_listening_path(set: "sibilants"))
    item = items.sole
    expect(item["contrast"]).to(eq("ㄐ-ㄓ"))
    expect(item["options"].pluck("main")).to(eq(%w[叫 照]))
    expect(item["options"][1 - item["answer"]]["why"]).to(eq(I18n.t("listening_drill.why.curled_front")))
  end

  it "keeps right and heard counts per pair and returns to the set last practiced" do
    post(practice_listening_path, params: {set: "t14", results: {"1-4" => [1, 2], "9-9" => [1, 1], "4-1" => [9, 3]}})
    post(practice_listening_path, params: {set: "t14", results: {"1-4" => [2, 2]}})

    expect(response).to(have_http_status(:no_content))
    expect(@authenticated_user.reload.listening_results).to(eq("1-4" => [3, 4], "4-1" => [3, 3]))

    get(practice_listening_path)
    expect(Nokogiri::HTML(response.body).at("main nav a[aria-current]")["href"]).to(end_with("set=t14"))
    expect(response.body).to(include("3/4"))
  end

  it "ignores counts of the wrong shape" do
    post(practice_listening_path, params: {set: "t14", results: {"1-4" => {"a" => "b"}, "4-1" => [{"a" => "b"}, 2]}})

    expect(response).to(have_http_status(:no_content))
    expect(@authenticated_user.reload.listening_results).to(eq("4-1" => [0, 2]))
  end

  it "holds neither merged rimes nor a set the page does not know" do
    data = Huayu::ListeningDrill::DATA.value

    expect(data["tones"].keys.size).to(eq(16))
    expect(data["sounds"].keys).to(match_array(Huayu::ListeningDrill::SOUNDS))
    expect(data["sounds"].values.flat_map(&:keys).join).not_to(match(/[ㄣㄥ]/))

    post(practice_listening_path, params: {set: "in_ing", results: {}})
    expect(response).to(have_http_status(:unprocessable_content))
  end
end
