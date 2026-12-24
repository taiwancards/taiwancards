# frozen_string_literal: true

require "rails_helper"

RSpec.describe Site::Exporter do
  let(:root) { Rails.root.join("tmp/site_spec_#{Process.pid}") }
  let(:io) { StringIO.new }

  let(:app_url) { "https://study.example.test" }
  let(:assets_url) { "https://assets.example.test" }

  let(:site_url) { "https://taiwancards.example" }

  let(:android_package) { nil }
  let(:android_fingerprints) { nil }

  before do
    allow(ENV).to(receive(:[]).and_call_original)
    allow(ENV).to(receive(:fetch).and_call_original)
    allow(ENV).to(receive(:[]).with("ASSETS_BASE_URL").and_return(assets_url))
    allow(ENV).to(receive(:[]).with("SITE_URL").and_return(site_url))
    allow(ENV).to(receive(:[]).with("APP_URL").and_return(app_url))
    allow(ENV).to(receive(:fetch).with("SITE_URL").and_return(site_url))
    allow(ENV).to(receive(:fetch).with("APP_URL").and_return(app_url))
    allow(ENV).to(receive(:[]).with("ANDROID_PACKAGE_NAME").and_return(android_package))
    allow(ENV).to(receive(:[]).with("ANDROID_CERT_FINGERPRINTS").and_return(android_fingerprints))
    SharedAssets.forget_stamps!
    described_class.new(root: root, io: io).call
  end

  after { SharedAssets.forget_stamps! }
  after { root.rmtree if root.exist? }

  def page(*parts) = root.join(*parts).read

  it "opens the bare address by the visitor's choice, browser or country, and still works without scripts" do
    fallback = page("index.html")

    expect(fallback).to(include("<noscript><meta http-equiv=\"refresh\" content=\"0; url=/en/\"></noscript>"))
    expect(fallback).to(include("/cdn-cgi/trace", "site_locale", "\"VN\":\"vi\"", "\"UA\":\"ru\""))
    expect(fallback).to(include("\"CH\":\"de\"", "var vetoes = {\"CH\":[\"fr\",\"it\",\"rm\"],\"LU\":[\"fr\"]}"))
    expect(fallback).to(include("\"ID\":\"id\"", "var legacy = {\"in\":\"id\"}"))
    expect(page("en", "index.html")).to(include("\"site_locale\", language.dataset"))
  end

  it "writes every page in every language, and keeps the old addresses alive" do
    expect(root.glob("**/index.html").map { |file| file.relative_path_from(root).to_s }).to(
      contain_exactly(
        "index.html",
        "en/index.html",
        "en/licenses/index.html",
        "en/privacy/index.html",
        "en/terms/index.html",
        "ru/index.html",
        "ru/licenses/index.html",
        "ru/privacy/index.html",
        "ru/terms/index.html",
        "vi/index.html",
        "vi/licenses/index.html",
        "vi/privacy/index.html",
        "vi/terms/index.html",
        "de/index.html",
        "de/licenses/index.html",
        "de/privacy/index.html",
        "de/terms/index.html",
        "id/index.html",
        "id/licenses/index.html",
        "id/privacy/index.html",
        "id/terms/index.html",
        "ja/index.html",
        "ja/licenses/index.html",
        "ja/privacy/index.html",
        "ja/terms/index.html",
        "licenses/index.html",
        "privacy/index.html",
        "terms/index.html",
        "research_tw/index.html",
        "research_cn/index.html"
      )
    )
  end

  it "sends each research short link on to its edition, unindexed and without scripts too" do
    {
      "tw" => ["zh-Hant-TW", "這句話，像臺灣人寫的嗎？"],
      "cn" => ["zh-Hans-CN", "这句话像大陆人写的吗？"]
    }.each do |edition, (lang, title)|
      html = page("research_#{edition}", "index.html")
      url = "#{app_url}/research_#{edition}"

      expect(html).to(
        include("lang=\"#{lang}\"", "<title>#{title}</title>", "<meta name=\"robots\" content=\"noindex\">")
      )
      expect(html).to(include("<meta http-equiv=\"refresh\" content=\"0; url=#{url}\">"))
      expect(html).to(include("location.replace(\"#{url}\")", "<a href=\"#{url}\">"))
    end

    expect(root.join("research")).not_to(exist)
    expect(page("robots.txt")).to(include("Disallow: /research_tw\n", "Disallow: /research_cn\n"))
  end

  it "renders each locale in its own language" do
    expect(page("en", "index.html")).to(match(/<html[^>]*lang="en"/))
    expect(page("ru", "index.html")).to(match(/<html[^>]*lang="ru"/))
    expect(page("vi", "index.html")).to(match(/<html[^>]*lang="vi"/))
    expect(page("de", "index.html")).to(match(/<html[^>]*lang="de"/))
    expect(page("id", "index.html")).to(match(/<html[^>]*lang="id"/))
  end

  it "keeps nothing that only a Rails request can satisfy" do
    html = page("en", "index.html")

    expect(html).not_to(include("csrf-token"))
    expect(html).not_to(include("csp-nonce"))
    expect(html).not_to(include("importmap"))
    expect(html).not_to(include("rel=\"manifest\""))
  end

  it "leaves no module script behind, since the static site has no import map" do
    root.glob("**/*.html").each { |file| expect(file.read).not_to(include("type=\"module\"")) }
  end

  it "carries the motion of the landing inline, on the landing alone" do
    expect(page("en", "index.html").scan("function startLandingMotion(root)").length).to(eq(1))
    expect(page("en", "index.html")).not_to(include("export function"))
    expect(page("en", "terms", "index.html")).not_to(include("startLandingMotion"))
  end

  it "sends app links to the app and keeps its own pages local" do
    html = page("en", "index.html")

    expect(html).to(include("href=\"#{app_url}/en/login\""))
    expect(html).to(include("href=\"/en/licenses\""))
    expect(html).not_to(include("href=\"#{app_url}/en/licenses\""))
  end

  it "points the russian pages at their own canonical url" do
    expect(page("ru", "index.html")).to(
      match(%r{rel="canonical"[^>]*href="[^"]*/ru/"|href="[^"]*/ru/"[^>]*rel="canonical"})
    )
  end

  it "offers each page in both languages to search engines, and names a default" do
    html = page("en", "index.html")

    expect(html.scan("rel=\"alternate\"").length).to(eq(I18n.available_locales.length + 1))
    I18n.available_locales.each do |locale|
      expect(html).to(include("hreflang=\"#{locale}\" href=\"#{site_url}/#{locale}/\""))
    end

    expect(html).to(include("hreflang=\"x-default\" href=\"#{site_url}/en/\""))
  end

  it "copies every stylesheet the pages ask for" do
    asked = page("en", "index.html").scan(%r{href="(/assets/[^"]+)"}).flatten

    expect(asked).not_to(be_empty)
    asked.each { |path| expect(root.join(path.delete_prefix("/"))).to(exist) }
  end

  it "lists both languages of the landing in the sitemap and points robots at it" do
    xml = root.join("sitemap.xml").read

    expect(xml).to(include("<loc>#{site_url}/en/</loc>"))
    expect(xml).to(include("<loc>#{site_url}/ru/</loc>"))
    expect(xml).to(include("hreflang=\"ru\" href=\"#{site_url}/ru/\""))
    expect(xml.scan("<loc>").length).to(eq(Site::Exporter::PAGES.size * I18n.available_locales.size))
    expect(root.join("robots.txt").read).to(include("Sitemap: #{site_url}/sitemap.xml"))
  end

  it "keeps the bare root alive and sends it on to a language" do
    html = page("index.html")

    expect(html).to(include("url=/en/"))
    expect(html).to(include("rel=\"canonical\" href=\"#{site_url}/en/\""))
    expect(html).to(include("navigator.language"))
  end

  it "still opens the menus once Stimulus is gone" do
    html = page("en", "licenses", "index.html")

    expect(html).to(include("data-menu-target=panel"))
  end

  it "offers no search box, since searching now needs an account" do
    expect(page("en", "licenses", "index.html")).not_to(include("data-search-target=input"))
  end

  it "opens the landing with its own introduction and sends the visitor to the app to start" do
    html = page("ru", "index.html")

    expect(Nokogiri::HTML5(html).text).to(include(I18n.t("landing.hero.lede.variety", locale: :ru).first))
    expect(html).to(include("href=\"#{app_url}/ru/login\""))
    expect(html).not_to(include("data-door"))
    expect(html).not_to(match(/action="\//))
  end

  it "leaves no form that needs a server to answer it" do
    root.glob("**/*.html").each { |page| expect(page.read).not_to(include("method=\"post\"")) }
  end

  it "switches language on the landing only" do
    expect(page("en", "index.html")).to(include("href=\"/ru/\""))
    expect(page("ru", "index.html")).to(include("href=\"/en/\""))
  end

  it "reads the legal pages in the language the visitor arrived in" do
    %w[licenses privacy terms].each do |name|
      expect(page("en", name, "index.html")).to(match(/<html[^>]*lang="en"/))
      expect(page("ru", name, "index.html")).to(match(/<html[^>]*lang="ru"/))
    end

    expect(page("ru", "terms", "index.html")).to(include(I18n.t("terms.title", locale: :ru)))
    expect(page("ru", "privacy", "index.html")).to(include(I18n.t("privacy.contact.heading", locale: :ru)))
  end

  it "points an old bare legal address at the english page as the canonical one" do
    %w[licenses privacy terms].each do |name|
      html = page(name, "index.html")

      expect(html).to(eq(page("en", name, "index.html")))
      expect(html).to(
        match(%r{rel="canonical"[^>]*href="#{site_url}/en/#{name}"|href="#{site_url}/en/#{name}"[^>]*rel="canonical"})
      )
      expect(html).to(include("hreflang=\"ru\" href=\"#{site_url}/ru/#{name}\""))
    end
  end

  it "opens the connections and preloads the face the page paints with" do
    html = page("en", "index.html")

    expect(html).to(include("rel=\"preconnect\" href=\"#{app_url}\""))
    expect(html).to(include("rel=\"preload\" as=\"font\""))
    expect(html).to(include(FontAssets.kai_core_url))
  end

  it "gives the legal pages a way back to the landing" do
    expect(page("privacy", "index.html")).to(include("TaiwanCards"))
  end

  it "keeps no font of its own once a shared origin serves them" do
    expect(root.glob("assets/*.css").map(&:read).join).not_to(match(%r{url\("/fonts/}))
    expect(root.join("fonts")).not_to(exist)
  end

  it "asks for fonts at the same address the app asks for them" do
    expect(root.glob("assets/*.css").map(&:read).join).to(include(FontAssets.kai_core_url))
  end

  it "bakes the counts in rather than leaving them to a server" do
    expect(page("en", "index.html")).to(
      include(ActiveSupport::NumberHelper.number_to_delimited(Lexeme.unrestricted.where(kind: :character).count))
    )
  end

  it "sends every place to start to the app, and carries the name hook without Stimulus" do
    html = page("en", "index.html")
    start = Nokogiri::HTML5(html).at_css("#tools")
    lesson = Site::Starts.new.first_named_lesson

    expect(start.css("dl a").pluck("href")).to(
      eq(["course", "course/#{lesson.slug}", "grammar", "graded", "exams"].map { |path| "#{app_url}/en/#{path}" })
    )
    expect(start.at_css("[data-controller='name-hook'] input[data-name-hook-target='name']")).to(be_present)
    expect(html).to(include("[data-name-hook-target=name]", "[data-name-hook-target=link]"))
    expect(html).to(include("base + \"#name=\" + encodeURIComponent(name)", "link.click()", "event.isComposing"))
    expect(html).not_to(include("?name="))
  end

  it "publishes no asset links while the Android app is not configured" do
    expect(root.join(described_class::ASSET_LINKS)).not_to(exist)
  end

  context("when the Android app is configured") do
    let(:android_package) { "app.taiwancards" }
    let(:android_fingerprints) { "0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF" }

    it "trusts the app from the static site with the very statement the app serves" do
      links = root.join(".well-known", "assetlinks.json")

      expect(links.read).to(eq(AndroidApp.asset_links.to_json))
      expect(JSON.parse(links.read).first).to(
        include(
          "relation" => ["delegate_permission/common.handle_all_urls"],
          "target" => include("namespace" => "android_app", "package_name" => "app.taiwancards")
        )
      )
    end

    it "lists the asset links among the files it published, so a stale copy counts as drift" do
      expect(Site.files(root).map { |file| file.relative_path_from(root).to_s }).to(
        include(".well-known/assetlinks.json")
      )
      expect(io.string).to(include(".well-known/assetlinks.json"))
    end
  end
end
