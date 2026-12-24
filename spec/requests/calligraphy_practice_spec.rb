# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Calligraphy practice aids", :no_auth do
  let(:files) { calligraphy_fixture }

  before { use_calligraphy(files) }

  def open(path)
    get("/en/calligraphy#{path}")
    expect(response).to(have_http_status(:ok))
    Nokogiri::HTML5(response.body)
  end

  it "offers the player by a button and keeps every other host out of the page" do
    video = open("/videos").at_css("[data-video=wash_video]")

    expect(video["data-video-embed-url-value"]).to(eq("https://www.youtube-nocookie.com/embed/abcdefghijk"))
    expect(video.at_css("button")).to(be_present)
    expect(video.at_css("a")["href"]).to(eq("https://www.youtube.com/watch?v=abcdefghijk"))
    expect(video.css("iframe, img")).to(be_empty)
  end

  it "leaves a video that may not be embedded as a link" do
    files["videos"][0]["embed"] = false
    video = open("/videos").at_css("[data-video=wash_video]")

    expect(video["data-controller"]).to(be_nil)
    expect(video.css("button")).to(be_empty)
    expect(video.css("a").size).to(eq(1))
  end

  it "tells a guest, and only a guest, that the practice sheet opens after sign-in" do
    sheet = "main a[href*='/copybook/sheet']"
    hint = I18n.t("calligraphy.after_sign_in")

    %w[/tools /structure].each do |path|
      links = open(path).css(sheet)
      expect(links).to(be_present)
      expect(links.map(&:text)).to(all(end_with(" #{hint}")))
    end

    sign_in(create(:user))
    expect(open("/structure").css(sheet).map(&:text)).to(all(eq(I18n.t("calligraphy.open_sheet"))))
  end

  it "lets only the player into a frame" do
    open("/videos")

    expect(response.headers["Content-Security-Policy"]).to(
      match(%r{frame-src https://www\.youtube-nocookie\.com(;|\z)})
    )
  end

  it "puts a video under the rule it names" do
    files["videos"][0]["rule"] = "even"
    page = open("/structure")

    expect(page.css("#even [data-video]").pluck("data-video")).to(eq(%w[wash_video]))
    expect(page.css("#own [data-video]")).to(be_empty)
  end

  it "keeps a panel for every tool behind the chooser on the first page and shows all of them on the page of pens" do
    panels = open("").css("[data-tool-chooser-target=panel]")
    expect(panels.pluck("data-tool")).to(eq(%w[gel soft_tip]))
    expect(panels).to(all(satisfy { |panel| panel.key?("hidden") }))

    page = open("/tools")
    expect(page.css("[data-tool-chooser-target=link]").pluck("href")).to(
      eq(%w[/en/calligraphy/tools#gel /en/calligraphy/tools#soft_tip])
    )
    expect(page.css("[data-tool-chooser-target=panel]").pluck("id", "hidden")).to(eq([["gel", nil], ["soft_tip", nil]]))
  end

  it "holds a hidden answer for every whole centimeter the sheets offer" do
    results = open("/brush").css("[data-brush-size-target=result]")

    expect(results.pluck("data-millimeters")).to(eq(%w[20 30 40 60 70 80]))
    expect(results).to(all(satisfy { |result| result.key?("hidden") }))
    expect(results[3].at_css("a")["href"]).to(include("cell=60", "tool=brush"))
  end

  it "has no size helper without the rule of the maker" do
    files["materials"].delete("size_rule")

    expect(open("/brush").at_css("[data-controller=brush-size]")).to(be_nil)
  end

  it "takes a photo without a form that could send it" do
    overlay = open("/check").at_css("[data-controller=photo-overlay]")

    expect(overlay.css("input[type=file]").size).to(eq(2))
    expect(overlay.css("input[name]")).to(be_empty)
    expect(overlay.ancestors("form")).to(be_empty)
    expect(overlay.css("form")).to(be_empty)
  end

  it "opens the untouched picture of a work, or the shown one when there is no other" do
    link = -> { open("/works").at_css("[data-work=stele] a.calligraphy-work") }

    expect(link.call["href"]).to(include("/calligraphy/stele-1a2b3c4d.jpg"))

    files["works"].find { |work| work["id"] == "stele" }["original"] = "stele-5e6f7a8b.jpg"
    expect(link.call["href"]).to(include("/calligraphy/stele-5e6f7a8b.jpg"))
    expect(link.call["aria-label"]).to(eq("Open the full picture: 曹全碑"))
    expect(link.call.at_css("img")["src"]).to(include("/calligraphy/stele-1a2b3c4d.jpg"))
  end
end
