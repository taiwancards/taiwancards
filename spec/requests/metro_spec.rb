# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Metro map" do
  def page
    opened(metro_path).tap { expect(response).to(have_http_status(:ok)) }
  end

  def cards(document, city)
    JSON.parse(
      document.at("#lesson-#{city} [data-controller=metro-map]")["data-metro-map-cards-value"]
    )
  end

  it "has a tab for every city" do
    document = page

    expect(document.css("[role=tab]").pluck("data-tab-name")).to(eq(%w[taipei taoyuan taichung kaohsiung]))
    expect(document.css("[role=tabpanel]").pluck("id"))
      .to(eq(%w[lesson-taipei lesson-taoyuan lesson-taichung lesson-kaohsiung]))
  end

  it "labels every station on the map and lists it below" do
    document = page

    Huayu::MetroMap.cities.each do |city|
      panel = document.at("#lesson-#{city.key}")
      keys = city.stations.map(&:key)

      expect(panel.css("svg text").pluck("data-label")).to(match_array(keys))
      expect(panel.css("ol button").pluck("data-station").uniq).to(match_array(keys))
      expect(cards(document, city.key).keys).to(match_array(keys))
    end
  end

  it "ships the card data every station needs, transfers included" do
    create(:lexeme, kind: :word, text: "臺北車站", meanings: {"en" => "Taipei Main Station (MRT station)"})
    document = page

    expect(cards(document, "taipei")["TRTC-R10"]).to(
      include(
        "text" => "台北車站",
        "zhuyin" => a_string_including("ㄔㄜ ㄓㄢˋ"),
        "official" => "Taipei Main Station",
        "meaning" => "Taipei Main Station (MRT station)",
        "lines" => ["淡水信義線 R10", "板南線 BL12", "桃園機場捷運 A1 台北車站"],
        "href" => dict_entry_path(text: "臺北車站")
      )
    )
    expect(cards(document, "kaohsiung")["KLRT-C5"]).not_to(include("href", "meaning"))
  end

  it "shows the Japanese name the operator gives" do
    read_in("ja")
    document = in_locale(:ja) { page }

    expect(cards(document, "kaohsiung")["KRTC-R17"]).to(include("official" => "ワールドゲームズ"))
  end
end
