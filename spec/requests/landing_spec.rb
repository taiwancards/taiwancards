# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Landing page" do
  it "welcomes a visitor who is not signed in", :no_auth do
    get(root_path)

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include(*I18n.t("landing.hero.heading")))
    expect(response.body).to(include(login_path))
  end

  it "offers every language as a flag in the navigation, and no font choice there", :no_auth do
    get("/en")

    navigation = Nokogiri::HTML5(response.body).at_css("header")
    flagged = LanguageFlagHelper::FLAGS.keys
    expect(flagged).to(match_array(Locales::ALL))
    expect(flagged).to(eq(%w[en vi id ja de ru]))
    expect(flagged).to(eq(I18n.available_locales.map(&:to_s)))
    expect(navigation.css("nav [lang]").pluck("lang")).to(eq(flagged))
    expect(navigation.css("nav svg").length).to(eq(Locales::ALL.length))
    expect(navigation.css("a[hreflang]").pluck("href")).to(eq((flagged - ["en"]).map { |code| "/#{code}" }))
    expect(navigation.at_css("nav [aria-current=true]")["lang"]).to(eq("en"))
    expect(navigation.at_css("[data-display-pref-css-value='font-kai']")).to(be_nil)
  end

  it "opens a bare address in the language of the visitor's country unless the browser says otherwise", :no_auth do
    {
      {"CF-IPCountry" => "VN", "Accept-Language" => "en-US,en;q=0.9"} => "/vi/grammar",
      {"CF-IPCountry" => "UA", "Accept-Language" => "uk-UA,uk;q=0.9,en;q=0.8"} => "/ru/grammar",
      {"CF-IPCountry" => "KZ"} => "/ru/grammar",
      {"CF-IPCountry" => "VN", "Accept-Language" => "ru-RU,ru;q=0.9"} => "/ru/grammar",
      {"CF-IPCountry" => "TW", "Accept-Language" => "en-US,en;q=0.9"} => "/en/grammar",
      {"CF-IPCountry" => "DE", "Accept-Language" => "en-US,en;q=0.9"} => "/de/grammar",
      {"CF-IPCountry" => "AT"} => "/de/grammar",
      {"CF-IPCountry" => "CH", "Accept-Language" => "fr-CH,fr;q=0.9,en;q=0.8"} => "/en/grammar",
      {"CF-IPCountry" => "LU", "Accept-Language" => "fr-LU"} => "/en/grammar",
      {"CF-IPCountry" => "FR", "Accept-Language" => "de-DE,de;q=0.9"} => "/de/grammar",
      {"CF-IPCountry" => "ID", "Accept-Language" => "en-US,en;q=0.9"} => "/id/grammar",
      {"CF-IPCountry" => "SG", "Accept-Language" => "id-ID,id;q=0.9"} => "/id/grammar",
      {"CF-IPCountry" => "TW", "Accept-Language" => "in"} => "/id/grammar"
    }.each do |headers, target|
      raw_get("/grammar", headers:)
      expect(response).to(redirect_to(target), headers.to_s)
    end

    cookies[:locale] = "en"
    raw_get("/grammar", headers: {"CF-IPCountry" => "VN"})
    expect(response).to(redirect_to("/en/grammar"))
  end

  it "never lets the country override a language written in the address", :no_auth do
    get("/en/grammar", headers: {"CF-IPCountry" => "VN"})

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(match(/<html[^>]*lang="en"/))
  end

  it "serves the Indonesian edition under its own prefix", :no_auth do
    %w[/id /id/grammar].each do |path|
      get(path)

      expect(response).to(have_http_status(:ok), path)
      expect(response.body).to(match(/<html[^>]*lang="id"/), path)
      expect(response.body).to(include("hreflang=\"id\""), path)
    end
  end

  it "stays reachable for a signed-in person and offers a way back into the app" do
    get(root_path)

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include(desk_path))
    expect(response.body).not_to(include(login_path))
  end

  it "states plainly what the app is, by its own name", :no_auth do
    get(root_path)

    expect(response.body).to(include(CGI.escapeHTML(I18n.t("meta.description"))))
    %i[en ru].each { |locale| expect(I18n.t("meta.description", locale:)).to(include("TaiwanCards")) }
  end

  it "says what the app is and what it is not, before anything else", :no_auth do
    get(root_path)

    is = response.body.index(CGI.escapeHTML(I18n.t("landing.is.heading")))
    isnt = response.body.index(CGI.escapeHTML(I18n.t("landing.isnt.heading")))

    expect(is).to(be_present)
    expect(isnt).to(be > is)
    expect(isnt).to(be < response.body.index(CGI.escapeHTML(I18n.t("landing.final.heading"))))
  end

  it "names what it will never become, in both locales", :aggregate_failures do
    %i[en ru].each do |locale|
      %w[game machine decks china course teacher ads].each do |key|
        expect(I18n.t("landing.isnt.items.#{key}", locale:)).to(be_present)
      end
    end
  end

  it "keeps every outside variety and exam off the Vietnamese landing", :no_auth do
    get("/vi")

    expect(response.body).not_to(include("HSK", "Trung Quốc", "giản thể"))
  end

  it "offers the visitor the other language as a plain link, needing no session", :no_auth do
    get("/en")

    expect(response.body).to(include("href=\"/ru\""))
    expect(response.body).not_to(include("/locale/"))
  end

  it "links its privacy policy and terms from the home page", :no_auth do
    get(root_path)

    expect(response.body).to(include(privacy_path, terms_path))
  end

  it "switches language only when the visitor asks, and moves the address with it", :no_auth do
    post("/locale/ru", headers: {"HTTP_REFERER" => "http://www.example.com/en"})

    expect(response).to(redirect_to("http://www.example.com/ru"))
    follow_redirect!
    expect(response.body).to(include(*I18n.t("landing.hero.heading", locale: :ru)))
  end

  it "remembers the choice for a visitor who arrives with no prefix at all", :no_auth do
    post("/locale/ru", headers: {"HTTP_REFERER" => "http://www.example.com/en"})

    raw_get("/")

    expect(response).to(redirect_to("/ru"))
  end

  it "lets the path segment beat a locale smuggled in through the query string", :no_auth do
    get("/ru?locale=en")

    expect(response.body).to(include(*I18n.t("landing.hero.heading", locale: :ru)))
  end

  it "never advertises restricted material", :no_auth do
    get(root_path)

    expect(response.body).not_to(include(textbook_path))
  end

  it "drops the signup pitch once the visitor is signed in" do
    get(root_path)

    expect(response.body).to(include(I18n.t("landing.open_app")))
    expect(response.body).not_to(include(I18n.t("landing.final.heading")))
    expect(response.body).not_to(include(I18n.t("landing.final.body")))
  end

  it "still pitches to a signed-out visitor", :no_auth do
    get(root_path)

    expect(response.body).to(include(I18n.t("landing.final.heading")))
  end

  it "announces the official audio and says whose it is", :no_auth do
    get(root_path)

    expect(response.body).to(include(I18n.t("landing.quality.items.audio.title")))
    expect(response.body).to(include(CGI.escapeHTML(I18n.t("landing.quality.items.audio.body"))))
  end

  it "keeps the sources one click away", :no_auth do
    get(root_path)

    expect(response.body).to(include(licenses_path))
  end

  it "orders the counts from radicals up to phrases", :no_auth do
    get(root_path)

    order = %i[radicals characters words].map { |key| response.body.index(I18n.t("landing.counts.#{key}")) }
    expect(order.compact).to(eq(order.compact.sort))
    expect(response.body).not_to(include("landing.counts.ranked"))
  end

  it "still states what the app is somewhere a reviewer can read it", :no_auth do
    get(root_path)

    expect(response.body).to(include(*I18n.t("landing.hero.heading").map { |line| CGI.escapeHTML(line) }))
    expect(response.body).to(include(CGI.escapeHTML(I18n.t("landing.hero.lede.variety").last)))
  end

  it "carries the app name that the OAuth consent screen is configured with", :no_auth do
    get(root_path)

    expect(I18n.t("app.name")).to(eq("TaiwanCards"))
    expect(response.body).to(include("TaiwanCards"))
  end

  it "explains what Google data is requested and why on the privacy page, without a login", :no_auth do
    get(privacy_path)

    expect(response.body).to(include(I18n.t("privacy_google.heading")))
    %w[signin drive limits].each do |key|
      expect(response.body).to(include(CGI.escapeHTML(I18n.t("privacy_google.#{key}"))))
    end

    expect(response.body).to(include("drive.file"))
  end

  it "reaches the privacy policy and terms from the home page, which is what a reviewer checks", :no_auth do
    get(root_path)

    expect(response.body).to(include(privacy_path))
    expect(response.body).to(include(terms_path))
  end

  it "states the purpose in English by default, which is what a reviewer sees", :no_auth do
    get(root_path)

    expect(I18n.default_locale).to(eq(:en))
    expect(response.body).to(include("ad-free flashcard app for learning Taiwanese Mandarin"))
  end

  it "promises no advertising freely, and promises no price only once", :no_auth do
    {en: [/\bfree\b/i, /\bno ads\b/i], ru: [/бесплатн/i, /реклам/i]}.each do |locale, (price, ads)|
      get("/#{locale}")
      text = response.body.gsub(/<[^>]+>/, " ")

      expect(text.scan(price).length).to(eq(1))
      expect(text.scan(ads).length).to(be >= 1)
    end
  end

  it "shows the same neutral card whatever page is shared", :no_auth do
    [root_path, login_path, privacy_path].each do |path|
      get(path)

      expect(response.body).to(include("content=\"#{I18n.t("meta.share_title")}\" property=\"og:title\""))
      expect(response.body).to(include("og.png"))
      expect(response.body).to(include("content=\"summary_large_image\""))
    end
  end

  describe "where to start", :no_auth do
    let(:starts) { Site::Starts.new }

    def start_section(locale)
      get("/#{locale}")
      Nokogiri::HTML5(response.body).at_css("#start")
    end

    it "follows the introduction and opens the course, the exam hall, the reader and grammar" do
      get("/en")
      sections = Nokogiri::HTML5(response.body).css("main > section")
      lesson = starts.first_named_lesson

      expect(sections[1]["id"]).to(eq("start"))
      expect(sections[1].at_css("h2").text).to(eq(I18n.t("landing.start.heading")))
      expect(sections[1].css("a").pluck("href")).to(
        eq(["/en/course", "/en/course/#{lesson.slug}", "/en/exams", "/en/graded", "/en/grammar"])
      )
    end

    it "lets a guest into every section it links" do
      start_section(:en).css("a").pluck("href").each do |href|
        get(href)
        expect(response).to(have_http_status(:ok), href)
      end
    end

    it "names each section as the navigation does, in every language" do
      I18n.available_locales.each do |locale|
        titles = start_section(locale).css("h3 a, a > span > span:first-child").map { |node|
          node.text.delete("→").strip
        }

        expect(titles).to(eq(%w[course exams graded grammar].map { |key| I18n.t("nav.#{key}", locale:) }), locale.to_s)
      end
    end

    it "counts what each section holds from the data behind it" do
      text = start_section(:en).text
      counts = {
        course: Huayu::CourseLessons.lessons.size,
        exams: Huayu::TocflPapers.published.size,
        graded: Graded::Library.all.size,
        grammar: Huayu::GrammarLessons.taught.size
      }

      expect(counts.values).to(all(be_positive))
      counts.each do |key, count|
        expect(starts.count(key)).to(eq(count))
        expect(text).to(include(I18n.t("landing.start.#{key}", count:)))
      end
    end

    def russian(key, count) = I18n.t("landing.start.#{key}", count:, locale: :ru)

    it "agrees the counts in Russian" do
      expect(russian(:course, 137)).to(include("137 уроков от Novice 1 до A2"))
      expect(russian(:exams, 30)).to(start_with("30 настоящих пробных"))
      expect(russian(:graded, 86)).to(start_with("86 рассказов"))
      expect(russian(:grammar, 582)).to(start_with("582 темы"))
      expect(russian(:grammar, 585)).to(start_with("585 тем "))
      expect(russian(:graded, 81)).to(start_with("81 рассказ, написанный "))
    end

    it "links the first lesson in which the learner is called by name" do
      lesson = starts.first_named_lesson
      slots = lesson.lines.flat_map { |line| Huayu::CoursePersona.pieces(line.zh) }.grep(Huayu::CoursePersona::Slot)

      expect(lesson.number).to(eq(1))
      expect(slots.map(&:name)).to(include("name"))
    end

    it "asks for a name without a form, so nothing typed can be sent anywhere" do
      hook = start_section(:en).at_css("[data-controller='name-hook']")
      field = hook.at_css("input[data-name-hook-target='name']")
      link = hook.at_css("a[data-name-hook-target='link']")

      expect(hook.ancestors("form")).to(be_empty)
      expect(field["name"]).to(be_nil)
      expect(field["placeholder"]).to(eq(I18n.t("landing.start.hook.placeholder")))
      expect(hook.at_css("label[for='#{field["id"]}']").text).to(eq(I18n.t("landing.start.hook.question")))
      expect(link["href"]).not_to(include("?", "#"))
      expect(link.text.strip).to(eq(I18n.t("landing.start.hook.open")))
      expect(hook.text).to(include(I18n.t("landing.start.hook.note")))
    end

    it "keeps the promise that nothing has to be sat through" do
      get("/en")

      expect(response.body).to(include(CGI.escapeHTML(I18n.t("landing.isnt.items.course"))))
    end
  end

  it "keeps marketing words out of the share text" do
    %i[en ru].each do |locale|
      text = "#{I18n.t("meta.share_title", locale:)} #{I18n.t("meta.share_description", locale:)}"
      expect(text).not_to(match(/free|бесплат|ad-free|без рекламы|подписк|subscription/i))
    end
  end
end
