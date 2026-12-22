# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Reading display" do
  let!(:lexeme) do
    create(
      :lexeme,
      kind: :character,
      text: "和",
      meanings: {"en" => "and", "ru" => "и"},
      readings: {"zhuyin" => "ㄏㄜˊ", "pinyin" => "hé"}
    )
  end

  it "shows the zhuyin and marks the pinyin as hideable" do
    get(character_path(text: "和"))

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("ㄏㄜˊ"))
    expect(response.body).to(match(/class="pinyin[^"]*"[^>]*>\s*hé/m))
  end

  it "renders the zhuyin in a larger class than the pinyin" do
    get(character_path(text: "和"))

    expect(response.body).to(match(/text-2xl[^>]*lang="zh-TW"[^>]*>\s*ㄏㄜˊ/m))
  end

  it "shows zhuyin alone until the reader asks for more" do
    get(character_path(text: "和"))

    expect(response.body).to(match(/<html[^>]*class="[^"]*no-pinyin/))
    expect(response.body).not_to(match(/<html[^>]*class="[^"]*no-zhuyin/))
  end

  it "adds pinyin when the cookie asks for it" do
    cookies[:readings] = "pinyin"

    get(character_path(text: "和"))

    expect(response.body).not_to(match(/<html[^>]*class="[^"]*no-pinyin/))
    expect(response.body).not_to(match(/<html[^>]*class="[^"]*no-zhuyin/))
  end

  it "drops both readings when the cookie turns them off" do
    cookies[:readings] = "off"

    get(character_path(text: "和"))

    expect(response.body).to(match(/<html[^>]*class="[^"]*no-zhuyin/))
    expect(response.body).to(match(/<html[^>]*class="[^"]*no-pinyin/))
  end

  it "has no China switch in the header and ignores the old cookie" do
    cookies[:show_china] = "1"
    get(character_path(text: "和"))

    expect(response.body).not_to(match(/<html[^>]*class="[^"]*show-china/))
    expect(response.body).not_to(include("pref-mark-china"))
    expect(response.body).not_to(include("data-controller=\"audio-rate\""))
  end

  it "sets characters in the kai face by default and ignores the old font cookie" do
    stylesheet = Rails.root.join("app/assets/tailwind/application.css").read
    expect(stylesheet).to(match(/--font-han:\s*"TW Kai"/))
    expect(stylesheet).to(match(/--font-hanzi:\s*var\(--font-han\)/))

    get(character_path(text: "和"))
    plain = Nokogiri::HTML5(response.body).at_css("html")["class"]

    cookies[:hanzi_font] = "sans"
    get(character_path(text: "和"))

    expect(Nokogiri::HTML5(response.body).at_css("html")["class"]).to(eq(plain))
    expect(response.body).not_to(include("hanzi_font"))
    expect(response.body).not_to(include("display-pref"))
  end

  it "offers the kai and sans switch in the header and applies the stored choice before paint" do
    get(character_path(text: "和"))

    page = Nokogiri::HTML5(response.body)
    switch = page.at_css("header button[data-controller='han-font']")
    boot = page.css("head script").find { |script| script.text.include?("han-font") }

    expect(switch["aria-label"]).to(eq(I18n.t("nav.han_font.kai")))
    expect(switch["data-han-font-sans-label-value"]).to(eq(I18n.t("nav.han_font.sans")))
    expect(switch.css(".han-switch-kai, .han-switch-sans").map(&:text)).to(eq(%w[楷 黑]))
    expect(boot["nonce"]).to(be_present)
    expect(boot.text).to(include("han-sans", switch["data-han-font-faces-url-value"]))
    expect(page.css("link[rel='stylesheet']").map { |link| link["href"] }).not_to(include(match(/sans_faces/)))
  end

  it "annotates a word whose syllables are separated by a full-width space" do
    word = create(
      :lexeme,
      kind: :word,
      text: "我們",
      meanings: {"en" => "we"},
      readings: {"zhuyin" => "ㄨㄛˇ　˙ㄇㄣ", "pinyin" => "wǒmen"}
    )

    get(dict_entry_path(text: word.text))

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("<ruby"))
    expect(Nokogiri::HTML5(response.body).css("ruby.zy rt").map(&:text)).to(include("ㄨㄛˇ"))
  end
end
