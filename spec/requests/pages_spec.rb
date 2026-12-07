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
    expect(response.body).to(include("NAER"))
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

  it "shows a postal address on both legal pages only when one is configured", :no_auth do
    get("/privacy")
    expect(response.body).not_to(include("1 Example Road"))

    allow(Site).to(receive(:postal_address).and_return("1 Example Road, Taipei"))
    %w[/privacy /terms].each do |path|
      get(path)
      expect(shown).to(include("#{Site::OPERATOR}1 Example Road, Taipei"))
      expect(response.body).not_to(include("Example Road"))
    end
  end

  it "links an Impressum from every German page once an address is configured", :no_auth do
    allow(Site).to(receive(:postal_address).and_return(nil))
    get(licenses_path(locale: :de))
    expect(Nokogiri::HTML5(response.body).at_css("footer a[href$=\"#contact\"]")).to(be_nil)

    allow(Site).to(receive(:postal_address).and_return("1 Example Road, Taipei"))
    get(licenses_path(locale: :de))
    expect(Nokogiri::HTML5(response.body).at_css("footer a[href$=\"/de/terms#contact\"]").text).to(eq("Impressum"))

    get(licenses_path(locale: :en))
    expect(Nokogiri::HTML5(response.body).at_css("footer a[href$=\"#contact\"]")).to(be_nil)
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

  it "states the audio version and that files are served unmodified", :no_auth do
    get(licenses_path)

    expect(response.body).to(include("20260626"))
    %i[en ru].each { |locale| expect(I18n.t("licenses.items.moe_audio", locale:)).to(be_present) }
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

  it "names the licence each third-party project really carries", :no_auth do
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
