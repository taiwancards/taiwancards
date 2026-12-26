# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Handwriting and stroke data" do
  it "renders the handwriting recognizer page" do
    get("/handwriting")
    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("data-controller=\"handwriting\""))
  end

  it(
    "gives the recognizer a message for a drawing too long to match",
    if: SharedAssets.carried?("json", HandwritingController::DATA)
  ) do
    get("/handwriting")
    expect(response.body).to(include("data-too-long=\"#{CGI.escapeHTML(I18n.t("handwriting.too_long"))}\""))
  end

  describe "stroke data endpoint", if: Huayu::StrokeData.available? do
    it "serves hanzi-writer stroke JSON for a known character" do
      get("/characters/#{CGI.escape("一")}/strokes")
      expect(response).to(have_http_status(:ok))
      data = response.parsed_body
      expect(data["strokes"]).to(be_an(Array).and(be_present))
      expect(data["medians"]).to(be_an(Array).and(be_present))
    end

    it "lets a guest's browser keep the strokes for a year", :no_auth do
      get("/characters/#{CGI.escape("一")}/strokes", headers: {"Accept" => "*/*"})

      expect(response.headers["Cache-Control"]).to(include("max-age=#{1.year.to_i}", "public"))
    end

    it "serves the same stroke JSON with and without a version in the address" do
      get("/characters/#{CGI.escape("一")}/strokes")
      bare = response.body
      get("/characters/#{CGI.escape("一")}/strokes", params: {v: Huayu::StrokeData.version})

      expect(response).to(have_http_status(:ok))
      expect(response.body).to(eq(bare))
    end

    it "serves stroke JSON to a reader whose interface writes Han" do
      get("/characters/#{CGI.escape("在")}/strokes", params: {locale: "ja"})
      expect(response).to(have_http_status(:ok))
      expect(response.parsed_body["character"]).to(eq("在"))
    end

    it "returns stroke data as UTF-8 text" do
      expect(Huayu::StrokeData.raw("在").encoding).to(eq(Encoding::UTF_8))
    end

    it "returns 404 for a character with no stroke data" do
      get("/characters/#{CGI.escape("𠀀")}/strokes")
      expect(response).to(have_http_status(:not_found))
    end
  end
end
