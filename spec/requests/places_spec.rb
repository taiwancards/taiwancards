# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Place names" do
  LINES = {
    "en" => "Village in Yuli Township, Hualien County",
    "ru" => "Деревня — посёлок Юйли, уезд Хуалянь",
    "vi" => "Thôn ở trấn Ngọc Lý, huyện Hoa Liên",
    "de" => "Dorf in Yuli, Landkreis Hualien",
    "id" => "Desa di Kota Kecil Yuli, Kabupaten Hualien",
    "ja" => "花蓮県玉里鎮にある村"
  }.freeze

  before do
    Place.create!(text: "花蓮縣", kind: "county", county: "花蓮縣", trust: "page", name_en: "Hualien County")
    Place.create!(
      text: "玉里鎮",
      kind: "township",
      county: "花蓮縣",
      township: "玉里鎮",
      trust: "page",
      name_en: "Yuli Township"
    )
    Place.create!(
      text: "長橋里",
      kind: "village",
      county: "花蓮縣",
      township: "玉里鎮",
      trust: "free",
      pinyin: "cháng qiáo lǐ",
      zhuyin: "ㄔㄤˊ ㄑㄧㄠˊ ㄌㄧˇ"
    )
    create(
      :lexeme,
      kind: :word,
      text: "花蓮縣",
      meanings: {
        "en" => "Hualien County",
        "ru" => "уезд Хуалянь",
        "vi" => "huyện Hoa Liên",
        "de" => "Landkreis Hualien",
        "ind" => "Kabupaten Hualien",
        "ja" => "花蓮県"
      }
    )
    create(
      :lexeme,
      kind: :word,
      text: "玉里鎮",
      meanings: {
        "ru" => "посёлок Юйли в уезде Хуалянь",
        "vi" => "trấn (thị trấn) Ngọc Lý thuộc huyện Hoa Liên"
      }
    )
    allow(Huayu::KanjiBridge).to(receive(:character) { |char| (char == "縣") ? double(jp: "県") : nil })
  end

  def text!(body) = ReadingText.create!(user: current_user, kind: :article, title: "T", body:)

  def payloads = Nokogiri::HTML(response.body).css(".place-name").map { |node| JSON.parse(node["data-place"]) }

  LINES.each do |locale, line|
    it "describes a place in the reader in #{locale}" do
      text = text!("我住長橋里。")
      read_in(locale)

      get("/#{locale}/reader/#{text.id}")

      expect(payloads).to(
        eq(
          [
            {
              "text" => "長橋里",
              "zhuyin" => "ㄔㄤˊ ㄑㄧㄠˊ ㄌㄧˇ",
              "pinyin" => "chángqiáolǐ",
              "line" => line,
              "href" => "/#{locale}/dict/#{CGI.escape("長橋里")}"
            }
          ]
        )
      )
    end
  end

  it "counts the namesakes instead of choosing one of them" do
    Place.create!(text: "長橋里", kind: "village", county: "高雄市", township: "鳳山區", trust: "free")
    text = text!("我住長橋里。")

    get("/en/reader/#{text.id}")

    expect(payloads.first["line"]).to(eq("2 places in Taiwan have this name"))
  end

  it "calls a 里 of a district a ward" do
    Place.create!(text: "海濱里", kind: "village", county: "新北市", township: "瑞芳區", trust: "free")

    get("/en/search", params: {q: "海濱里"})

    expect(response.body).to(include("Urban village (里) in"))
  end

  it "lists places in both searches" do
    get("/en/search", params: {q: "長橋"})
    expect(response.body).to(include("長橋里", LINES["en"]))

    get("/en/search", params: {q: "長橋", frame: 1})
    expect(response.body).to(include("長橋里", LINES["en"]))
  end

  it "shows a place in the dictionary search it links to" do
    get("/en/dict", params: {q: "長橋里"})

    expect(response.body).to(include(LINES["en"]))
  end

  it "opens a place as a dictionary page for a guest and for a user", :no_auth do
    path = "/en/dict/#{CGI.escape("長橋里")}"

    get(path)
    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include(LINES["en"], "noindex, follow"))
    expect(response.body).not_to(include(I18n.t("words.not_in_dictionary", locale: :en)))
    expect(response.headers["Cache-Control"]).to(include("public", "s-maxage="))

    sign_in
    get(path)
    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include(LINES["en"]))
  end

  it "still answers 404 for a name nobody knows, and for the start of a longer one" do
    ["長橋", "沒這里"].each do |name|
      get("/en/dict/#{CGI.escape(name)}")
      expect(response).to(have_http_status(:not_found))
    end
  end

  it "sends the 台 spelling of a place to the 臺 one" do
    Place.create!(text: "臺新街", kind: "road", county: "花蓮縣", township: "玉里鎮", trust: "free")

    get("/en/dict/#{CGI.escape("台新街")}")

    expect(response).to(redirect_to(dict_entry_path("臺新街")))
  end
end
