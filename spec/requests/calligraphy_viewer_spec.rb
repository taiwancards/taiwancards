# frozen_string_literal: true

require "rails_helper"

RSpec.describe "The script viewer", :no_auth do
  let(:composed) { {"composed" => ["丟"]} }

  before do
    use_calligraphy(calligraphy_fixture)
    allow(Huayu::Calligraphy::SEAL).to(receive(:value) { composed })
    allow(Huayu::StrokeData).to(receive(:has?) { |char| char != "国" })
  end

  def viewer(char = nil)
    get("/en/calligraphy/scripts", params: {char:}.compact)
    expect(response).to(have_http_status(:ok))
    Nokogiri::HTML5(response.body).at_css("#viewer")
  end

  def column(script, char) = viewer(char).at_css("[data-viewer=#{script}]")

  def note(char) = column("seal", char).css("[data-key]:not([hidden])").pluck("data-key")

  it "starts with 永 and accepts a character from the address" do
    expect(viewer.at_css("[data-viewer=regular] .han-model").text).to(eq("永"))
    expect(viewer("馬").at_css("[data-viewer=regular] .han-model").text).to(eq("馬"))
  end

  it "keeps to 永 and says what to type when the Ministry has no such form" do
    document = viewer("国")

    expect(document.at_css("[data-viewer=regular] .han-model").text).to(eq("永"))
    expect(document.at_css("[data-script-viewer-target=hint]").text).to(include(I18n.t("calligraphy.viewer.hint")))
  end

  it "gives the size of each whole font and asks the browser for none of them" do
    document = viewer

    expect(document.at_css("[data-viewer=clerical] button").text).to(include("5.1 MB"))
    expect(document.at_css("[data-viewer=seal] button").text).to(include("20.9 MB"))
    expect(response.body).not_to(match(/@font-face|<link[^>]+(?:moe-li|chongxi)/))
  end

  it "names the standard of the regular form and says nothing of licenses" do
    document = viewer

    expect(document.at_css("[data-viewer=regular] [data-label=standard_form]")).to(be_present)
    expect(document.text).not_to(match(/CC BY|licen[sc]e/i))
  end

  it "offers the stroke order beside the regular script alone" do
    expect(viewer.css("[data-controller=hanzi-writer]").map { |node| node.ancestors("article").first["data-viewer"] })
      .to(
        eq(%w[regular])
      )
  end

  it "hides a script whose font does not draw the character" do
    expect(column("seal", "彞")["hidden"]).to(eq(""))
    expect(column("clerical", "彞")["hidden"]).to(be_nil)
    expect(column("clerical", "仨")["hidden"]).to(eq(""))
  end

  it "tells an attested seal form from a composed one" do
    expect(note("永")).to(eq(%w[seal_attested]))
    expect(note("丟")).to(eq(%w[seal_composed]))
  end

  it "speaks of the seal font in general when the list is not at hand" do
    composed.clear

    expect(note("永")).to(eq(%w[seal_general]))
  end

  it "shows works of the running and cursive scripts, those with the character first" do
    files = calligraphy_fixture
    letter = files["works"].find { |work| work["id"] == "letter" }
    files["works"] << letter.merge("id" => "poem", "characters" => ["馬"])
    use_calligraphy(files)

    expect(viewer.css("[data-work]").pluck("data-work")).to(eq(%w[letter poem]))
    expect(viewer("馬").css("[data-work]").pluck("data-work")).to(eq(%w[poem letter]))
  end

  it "shows the old forms only of a character that has them, as history" do
    expect(viewer.at_css("[data-script-viewer-target=history]")["hidden"]).to(eq(""))

    history = viewer("馬").at_css("[data-script-viewer-target=history]")
    expect(history["hidden"]).to(be_nil)
    expect(history.css("[data-script-viewer-target=eras]:not([hidden])").pluck("data-character")).to(eq(%w[馬]))
    expect(history.at_css("[data-label=history_not_model]")).to(be_present)
  end

  context("when another page leads to it") do
    before { %w[馬 国].each { |text| create(:lexeme, kind: :character, text:) } }

    def links(path)
      get(path)
      expect(response).to(have_http_status(:ok))
      expect(response.headers["Cache-Control"]).to(include("public", "s-maxage="))
      Nokogiri::HTML5(response.body).css("main a[href*='/calligraphy/scripts']").map { |link|
        CGI.unescape(link["href"])
      }
    end

    it "opens a character of the regular script from its page and from the table of old forms" do
      expect(links("/en/characters/#{CGI.escape("馬")}")).to(eq(["/en/calligraphy/scripts?char=馬#viewer"]))
      expect(links("/en/characters/#{CGI.escape("国")}")).to(be_empty)

      allow(Huayu::HanziStructure).to(receive(:any?).and_return(true))
      expect(links("/en/hanzi")).to(include("/en/calligraphy/scripts?char=馬#viewer"))
    end

    it "is not offered while the section has nothing to show" do
      use_calligraphy({})

      expect(links("/en/characters/#{CGI.escape("馬")}")).to(be_empty)
      expect(links("/en/hanzi")).to(be_empty)
    end
  end
end
