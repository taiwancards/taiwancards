# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Map of Taiwan" do
  def place(text, kind, county, township = nil, **rest)
    Place.create!(text:, kind:, county:, township:, trust: "page", **rest)
  end

  def card(**params)
    get(map_card_path, params:)
    Nokogiri::HTML.fragment(response.body)
  end

  it "opens for a guest with the addresses of the map files" do
    get(map_path, params: {q: "九份"})

    expect(response).to(have_http_status(:ok))
    root = Nokogiri::HTML(response.body).at_css("[data-controller=map]")
    settings = JSON.parse(root["data-map-settings-value"])
    expect(settings).to(
      include(
        "base" => a_string_matching(%r{/map/taiwan-\h{8}\.pmtiles}),
        "places" => a_string_matching(%r{/map/places-\h{8}\.pmtiles}),
        "worker" => a_string_matching(/maplibre-gl-worker/),
        "card" => map_card_path,
        "search" => map_search_path
      )
    )
    expect(root["data-map-query-value"]).to(eq("九份"))
    expect(root.css("[data-map-box-param]").map { |button| button.text.strip }).to(
      eq(Huayu::TaiwanMap::ISLANDS.keys)
    )
  end

  it "shows a picture with its credit until the map is opened" do
    get(map_path)

    poster = Nokogiri::HTML(response.body).at_css("[data-map-target=poster]")
    expect(poster.at_css("img")["src"]).to(match(%r{map/taiwan-\h{8}\.webp}))
    expect(poster.at_css("button").text.strip).to(eq(I18n.t("map.open")))
    expect(poster.at_css("a")["href"]).to(eq("https://www.openstreetmap.org/copyright"))
  end

  it "finds places with coordinates by characters, pinyin and English" do
    place(
      "九份",
      "settlement",
      "新北市",
      "瑞芳區",
      latitude: 25.1,
      longitude: 121.8,
      pinyin: "jiǔ fèn",
      name_en: "Jiufen"
    )
    place(
      "九份二山",
      "mountain",
      "南投縣",
      "國姓鄉",
      latitude: 23.9,
      longitude: 120.8,
      pinyin: "jiǔ fèn èr shān"
    )
    place("九份", "road", "臺南市", "東區", pinyin: "jiǔ fèn")

    ["九份", "jiufen", "Jiǔ fèn"].each do |query|
      get(map_search_path, params: {q: query})
      expect(response.parsed_body.pluck("text")).to(eq(%w[九份 九份二山]), query)
    end

    get(map_search_path, params: {q: "'; --"})
    expect(response.parsed_body).to(eq([]))
  end

  it "finds a place by its meaning in the language of the reader" do
    create(
      :lexeme,
      kind: :word,
      text: "太魯閣",
      meanings: {"en" => "Taroko Gorge", "ru" => "ущелье Тароко"}
    )
    create(:lexeme, kind: :word, text: "臺北", meanings: {"en" => "Taipei", "ru" => "Тайбэй"})
    place("太魯閣", "sight", "花蓮縣", "秀林鄉", latitude: 24.1, longitude: 121.6)
    place("臺北市", "county", "臺北市", latitude: 25.0, longitude: 121.5)

    found = {"en" => "gorge", "ru" => "Тайбэй"}.map do |locale, query|
      read_in(locale)
      get("/#{locale}/map/search", params: {q: query})
      response.parsed_body.pluck("text")
    end

    expect(found).to(eq([["太魯閣"], ["臺北市"]]))
  end

  it "reads a street by the name its sections share" do
    place(
      "忠孝東路",
      "road",
      "臺北市",
      "大安區",
      pinyin: "zhōng xiào dōng lù",
      zhuyin: "ㄓㄨㄥ ㄒㄧㄠˋ ㄉㄨㄥ ㄌㄨˋ"
    )

    shown = card(name: "忠孝東路四段216巷", kind: "road", county: "臺北市", township: "大安區")

    expect(shown.text).to(include("ㄓㄨㄥ ㄒㄧㄠˋ ㄉㄨㄥ ㄌㄨˋ"))
    expect(shown.at_css(".text-2xl").text).to(eq("忠孝東路"))
    expect(shown.text).to(include("忠孝東路四段216巷"))
  end

  it "shows no kind when the address names none" do
    expect(card(name: "學校").text).not_to(include("{"))
  end

  it "sends the borders of a township instead of a point" do
    place("瑞芳區", "township", "新北市", latitude: 25.1, longitude: 121.8)

    get(map_search_path, params: {q: "瑞芳"})

    expect(response.parsed_body.first["box"]).to(eq(Huayu::TaiwanMap.area("新北市", "瑞芳區")))
  end

  it "describes the place of the township that was tapped" do
    place(
      "中正路",
      "road",
      "臺北市",
      "士林區",
      pinyin: "zhōng zhèng lù",
      zhuyin: "ㄓㄨㄥ ㄓㄥˋ ㄌㄨˋ"
    )

    shown = card(name: "中正路", kind: "road", county: "臺北市", township: "士林區")

    expect(shown.text).to(include("中正路", "ㄓㄨㄥ ㄓㄥˋ ㄌㄨˋ", I18n.t("places.kinds.road")))
    expect(CGI.unescape(shown.at_css("a[target=_blank]")["href"])).to(end_with("/dict/中正路"))
  end

  it "teaches the word for a shop and escapes the name" do
    create(:lexeme, kind: :word, text: "便利商店", meanings: {"en" => "convenience store"})

    shown = card(name: "<b>7-ELEVEN</b>", kind: "convenience", county: "臺北市", township: "大安區")

    expect(shown.text).to(include("<b>7-ELEVEN</b>", "便利商店", "convenience store"))
    expect(shown.css("b")).to(be_empty)
  end

  it "states who administers and who claims the disputed islands" do
    expect(card(name: "釣魚臺列嶼", kind: "island").text).to(include(I18n.t("map.disputed")))
  end

  it "answers nothing without a name" do
    get(map_card_path)

    expect(response).to(have_http_status(:not_found))
  end

  it "links a place page to the map only when the place has coordinates" do
    place("甲仙橋", "bridge", "高雄市", "甲仙區", latitude: 23.1, longitude: 120.6)
    place("乙仙橋", "bridge", "高雄市", "甲仙區")

    links = %w[甲仙橋 乙仙橋].map do |name|
      get(dict_entry_path(text: name))
      Nokogiri::HTML(response.body).css("a[target=_blank]").pluck("href").grep(%r{/map\?})
    end

    expect(links.map(&:any?)).to(eq([true, false]))
  end
end
