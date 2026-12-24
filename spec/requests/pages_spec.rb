# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Pages" do
  def shown
    Nokogiri::HTML5(response.body).tap { |page| page.css(".hidden").each(&:remove) }.text
  end

  it "renders the footer with the developer link and a licenses link" do
    get("/desk")
    expect(response.body).to(include("https://github.com/denpatin"))
    expect(response.body).to(include(licenses_path))
  end

  it "dates the footer from the launch year to the current one" do
    get("/desk")

    expect(response.body).to(include("#{ApplicationHelper::LAUNCH_YEAR}–#{Time.current.year}"))
  end

  it "shows a single year while the launch year is still running" do
    travel_to(Time.zone.local(ApplicationHelper::LAUNCH_YEAR, 6, 1)) do
      get("/desk")

      expect(response.body).to(include(ApplicationHelper::LAUNCH_YEAR.to_s))
    end
  end

  it "renders the licenses page with open-source attribution" do
    get("/licenses")
    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("CC-CEDICT", "Make Me a Hanzi"))
    expect(response.body).to(include("國家教育研究院"))
  end

  it "credits the TOCFL committee for every kind of exam material", :no_auth do
    get("/licenses")

    links = Nokogiri::HTML5(response.body).css("[data-exam-credit]").to_h do |credit|
      expect(credit.text).to(include("國家華語測驗推動工作委員會"))
      [credit["data-exam-credit"], credit.at("a")["href"]]
    end

    expect(links).to(eq(%w[mock real bank speaking].index_with { |kind| Huayu::TocflExam::OFFICIAL[kind.to_sym] }))
  end

  it "renders a public privacy policy page", :no_auth do
    allow(Site).to(receive(:support_email).and_return("support@example.test"))
    get("/privacy")
    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("Privacy Policy"))
    expect(response.body).to(include(I18n.t("privacy_google.heading")))
    expect(response.body).to(include("drive.file"))
    expect(shown).to(include("support@example.test"))
    expect(response.body).not_to(include("support@example.test"))
  end

  it "renders a public terms of service page", :no_auth do
    allow(Site).to(receive(:support_email).and_return("support@example.test"))
    get("/terms")
    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("Terms of Service"))
    expect(response.body).to(include("Acceptable use"))
    expect(shown).to(include("support@example.test"))
    expect(response.body).not_to(include("support@example.test"))
  end

  it "names the author and the city in the way each edition writes them", :no_auth do
    contacts = {
      en: ["Den Patin 丁丹旭", "Taipei, Taiwan"],
      id: ["Den Patin 丁丹旭", "Taipei, Taiwan"],
      de: ["Den Patin 丁丹旭", "Taipeh, Taiwan"],
      ru: ["Den Patin 丁丹旭 (Дэн Патин)", "Тайбэй, Тайвань"],
      vi: ["Den Patin 丁丹旭 (Đinh Đăng Hùng)", "Đài Bắc, Đài Loan"],
      ja: ["Den Patin 丁丹旭 (丹羽 暖)", "台湾・台北"]
    }

    contacts.each do |locale, (name, place)|
      [privacy_path(locale:), terms_path(locale:)].each do |path|
        get(path)
        paragraphs = Nokogiri::HTML5(response.body).css("#contact p")
        expect(paragraphs.size).to(eq(2))
        expect(paragraphs.last.text.strip).to(eq("#{name}中華民國臺灣臺北市 (#{place})"))
        expect(
          response.body.scan("中華民國臺灣臺北市 (").size +
            response.body.scan("中華民國臺灣臺北市</span> (").size
        )
          .to(eq(2))
      end
    end
  end

  it "leaves the mail link for the browser to build", :no_auth do
    allow(Site).to(receive(:support_email).and_return("support@example.test"))
    get("/terms")

    link = Nokogiri::HTML5(response.body).at_css("#contact a[data-controller=veil]")
    expect(link["href"]).to(be_nil)
    expect(Base64.strict_decode64(link["data-veil-code-value"]).reverse).to(eq("support@example.test"))
    expect(response.body).not_to(include("mailto:"))
  end

  it "links the Google data policy inside its sentence", :no_auth do
    get("/privacy")

    sentence = Nokogiri::HTML5(response.body).at_css("#google-data a[href*=\"api-services-user-data-policy\"]").parent
    expect(sentence.text).to(
      include("will adhere to the Google API Services User Data Policy, including the Limited Use requirements")
    )
  end

  it "credits the MOE audio in the exact wording the license requires", :no_auth do
    get(licenses_path)

    expect(response.body).to(include(CGI.escapeHTML(Huayu::MoeAudio::ATTRIBUTION)))
    expect(response.body).to(include(Huayu::MoeAudio::SOURCE_URL))
    expect(response.body).to(include("CC BY-ND 3.0 TW"))
    expect(response.body).to(include("creativecommons.org/licenses/by-nd/3.0/tw"))
  end

  it "states the audio version", :no_auth do
    get(licenses_path)

    expect(response.body).to(include("20260626"))
    %i[en ru].each { |locale| expect(I18n.t("licenses.items.moe_audio", locale:)).to(be_present) }
  end

  it "credits the makers of the whole fonts and every calligraphy picture and document we host", :no_auth do
    files = calligraphy_fixture.slice("works", "downloads")
    files["works"].first.merge!(
      "license" => "CC BY 4.0",
      "license_url" => "https://creativecommons.org/licenses/by/4.0/",
      "changes" => %w[cropped reduced]
    )
    use_calligraphy(files)
    get(licenses_path)
    document = Nokogiri::HTML5(response.body)
    credits = document.css("#calligraphy [data-credit]")

    expect(document.text).to(
      include("中華民國教育部 · Ministry of Education", "中央研究院 · Academia Sinica")
    )
    expect(credits.pluck("data-credit")).to(eq(%w[stele plan]))
    expect(credits.first.text.squish).to(eq("曹全碑 (cropped, reduced)"))
    expect(document.css("#calligraphy a").pluck("href")).to(
      eq(%w[https://creativecommons.org/licenses/by/4.0/ https://example.org/w https://example.org/plan])
    )
    expect(document.at_css("#calligraphy").text).to(include("某館", "王老師 · 甲國小"))
    expect(document.at_css("#calligraphy").text).not_to(include("nothing stated"))
  end

  it "names no calligraphy credit while nothing is hosted", :no_auth do
    use_calligraphy({})
    get(licenses_path)

    expect(Nokogiri::HTML5(response.body).at_css("#calligraphy")).to(be_nil)
  end

  it "features every own open project with every place it is published", :no_auth do
    get(licenses_path)

    featured = Nokogiri::HTML5(response.body).at_css("section[aria-labelledby='open-work']")
    links = featured.css("a").map { |link| link["href"] }

    expect(links).to(include(*Site::OpenWork.entries.flat_map { |entry| entry.homes.map(&:url) }))
    expect(links).to(
      include(
        "https://github.com/taiwancards/taiwan-strokes",
        "https://www.npmjs.com/package/taiwan-phonetics",
        "https://rubygems.org/gems/twfilter",
        "https://huggingface.co/datasets/taiwan-corpora/twsyllables"
      )
    )
    expect(featured.text).to(include(I18n.t("licenses.projects_lead")))
  end

  it "names the license each third-party project really carries", :no_auth do
    get(licenses_path)

    cards = Nokogiri::HTML5(response.body).css(".rounded-xl").to_h { |card| [card.at_css("a")&.text, card.text] }

    expect(cards.fetch("HanziLookupJS")).to(include("GPL-3.0"))
    expect(cards.fetch("Make Me a Hanzi")).to(include("LGPL-3.0-or-later"))
    expect(cards.fetch("FSRS · py-fsrs")).to(include("MIT"))
    expect(response.body).to(include("#{Huayu::StrokeData::ATTRIBUTION} (CC BY-NC-ND 3.0 TW)"))
  end

  it "renders the licenses page in every language", :no_auth do
    I18n.available_locales.each do |locale|
      get(licenses_path(locale:))

      expect(response).to(have_http_status(:ok))
      expect(response.body).to(include(CGI.escapeHTML(I18n.t("licenses.statistics_title", locale:))))
    end
  end

  it "names every Google permission the app actually asks for", :no_auth do
    base = File.read(Rails.root.join("config/initializers/omniauth.rb"))[/scope: "([^"]+)"/, 1]
    requested = [base, User::DRIVE_CONSENT_SCOPE]
      .flat_map { |scope| scope.split(",") }
      .map { |scope| scope.split("/").last }
      .uniq

    get("/privacy")

    expect(requested).to(include("drive.file"))
    requested.each { |scope| expect(response.body).to(include(scope)) }
  end
end
