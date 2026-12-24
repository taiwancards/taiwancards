# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Calligraphy", :no_auth do
  let(:pages) { Huayu::Calligraphy::PAGES + Huayu::Calligraphy::SCRIPTS }

  def address(page, locale = "en")
    tail = page == "start" ? nil : page
    tail = "scripts/#{page}" if Huayu::Calligraphy::SCRIPTS.include?(page)
    ["/#{locale}/calligraphy", tail].compact.join("/")
  end

  def page = Nokogiri::HTML5(response.body)

  def open(name, locale = "en")
    get(address(name, locale))
    expect(response).to(have_http_status(:ok), "#{locale} #{name}")
    page
  end

  def strip = page.at_css("main nav[aria-label='#{I18n.t("nav.calligraphy")}']")

  context("without content") do
    before { use_calligraphy({}) }

    it "opens every page in every language with its heading alone" do
      Locales::ALL.each do |locale|
        pages.each do |name|
          document = open(name, locale)

          expect(document.at_css("h1").text).to(include(I18n.t("calligraphy.pages.#{name}", locale:)))
          expect(document.css("main h2, main h3, main article")).to(be_empty, "#{locale} #{name}")
          expect(document.at_css("meta[name=robots]")["content"]).to(eq("noindex, follow"))
        end
      end
    end

    it "is offered nowhere" do
      get("/en/menu")
      expect(page.css("a[href*='calligraphy']")).to(be_empty)

      get("/en/copybook")
      expect(page.css("a[href*='calligraphy']")).to(be_empty)

      expect(Site::Sitemap.new(origin: "http://x").paths_for("pages").grep(%r{\A/calligraphy})).to(be_empty)
    end
  end

  context("with content") do
    before { use_calligraphy(calligraphy_fixture) }

    it "opens every page in every language and lets a shared cache hold it" do
      Locales::ALL.each do |locale|
        pages.each do |name|
          open(name, locale)

          expect(response.headers["Cache-Control"]).to(include("public", "s-maxage="), "#{locale} #{name}")
          expect(response.headers["Set-Cookie"]).to(be_blank)
          expect(response.body).not_to(include("translation missing", "translation_missing"))
        end
      end
    end

    it "speaks the language of the reader" do
      expect(open("brush", "ru").at_css("#wash h2").text).to(eq("Wash the brush [ru]"))
      expect(open("brush", "id").at_css("#wash h2").text).to(eq("Wash the brush [ind]"))
    end

    it "shows the strip of the section on every page and marks where the reader is" do
      open("brush")
      expect(strip.css("a").size).to(eq(Huayu::Calligraphy::PAGES.size))
      expect(strip.css("[aria-current=page]").pluck("href")).to(eq(["/en/calligraphy/brush"]))

      open("clerical")
      expect(strip.css("[aria-current=page]").pluck("href")).to(eq(["/en/calligraphy/scripts"]))
    end

    it "marks the section in the main menu on the page of a script too" do
      %w[scripts clerical].each do |name|
        marked = open(name).css("nav[aria-label='#{I18n.t("nav.sections")}'] a.bg-muted").pluck("href")

        expect(marked).to(eq(["/en/calligraphy"]), name)
      end
    end

    it "names a script once where the reader's language writes it in characters" do
      expect(open("clerical", "ja").at_css("h1").text.strip).to(eq("隷書"))
      expect(open("clerical", "en").at_css("h1").text.squish).to(eq("Clerical script 隸書"))
    end

    it "lists and links a page only when it has something to show" do
      use_calligraphy(calligraphy_fixture.except("hand"))
      paths = Site::Sitemap.new(origin: "http://x").paths_for("pages").grep(%r{\A/calligraphy})

      open("start")
      links = page.css("main a").pluck("href")

      expect(links).to(include("/en/calligraphy/tools", "/en/calligraphy/scripts/regular"))
      expect(links).not_to(include("/en/calligraphy/hand"))
      expect(paths).to(include("/calligraphy", "/calligraphy/tools", "/calligraphy/scripts/clerical"))
      expect(paths).not_to(include("/calligraphy/hand", "/calligraphy/scripts/seal"))
    end

    it "draws every kind of block" do
      open("brush")

      expect(page.css("#wash ol li").map(&:text)).to(eq(["Let water run down.", "Hang it up."]))
      expect(page.css("#wash a").pluck("href")).to(include("/en/dict/#{ERB::Util.url_encode("兼毫")}"))
      expect(page.css("#open dt").map(&:text)).to(eq(["One plan", "One maker"]))

      open("tools")
      expect(page.css("#groups ul li").map(&:text)).to(eq(%w[Fixed Pressure]))

      open("hand")
      expect(page.at_css("#brush_grip > p").text).to(eq("Firm fingers, an empty palm."))
    end

    it "names the model of a stroke and the standard form of the characters" do
      open("strokes")

      expect(page.at_css("#heng_steps [data-model]").text).to(eq(I18n.t("calligraphy.models.school")))
      expect(page.at_css("#needle [data-model]").text).to(eq(I18n.t("calligraphy.models.ou")))

      open("structure")
      expect(page.at_css("#even [data-label=standard_form]")).to(be_present)
    end

    it "teaches without a word on sources, licenses or who keeps a thing" do
      pages.each do |name|
        text = open(name, "ja").at_css("main").text

        expect(text).not_to(include("毛筆保養", "某館", "開放使用", "甲國小", "CC BY"), name)
        expect(page.css("main [data-label=ours], main a[href*='license']")).to(be_empty, name)
      end
    end

    it "sets the note for Japanese readers beside the word in their edition alone" do
      create(
        :lexeme,
        kind: :word,
        text: "毛筆",
        readings: {"zhuyin" => "ㄇㄠˊ ㄅㄧˇ"},
        meanings: {"en" => "writing brush"}
      )

      expect(open("words", "ja").at_css("#brushes a").text).to(include("日本語の「筆」です。"))
      expect(open("words", "en").at_css("#brushes a").text).not_to(include("日本語"))
    end

    it "leaves out what a removed record named" do
      open("clerical")

      expect(page.css("[data-work]").pluck("data-work")).to(eq(%w[stele]))
    end

    it "shows a picture of a taken work and links the title of the others" do
      open("works")
      stele = page.at_css("[data-work=stele]")

      expect(stele.at_css("img").to_h).to(
        include("src" => a_string_including("/calligraphy/stele-1a2b3c4d.jpg"), "width" => "1600", "height" => "2400")
      )
      expect(stele.text).to(include("曹全碑", "185"))
      expect(page.at_css("[data-work=letter] img")).to(be_nil)
      expect(page.at_css("[data-work=letter] a")["href"]).to(eq("https://example.org/w"))

      get("/en/calligraphy/works?script=running")
      expect(page.css("[data-work]").pluck("data-work")).to(eq(%w[letter]))
    end

    it "sorts the videos by topic in the order of the path" do
      open("videos")

      expect(page.css("[data-topic]").pluck("data-topic")).to(eq(%w[grip stroke care script]))
      expect(page.at_css("[data-video=wash_video]").text).to(include("影片wash", "2:05", "Washing a brush."))
      expect(page.css("details [data-video]").pluck("data-video")).to(eq(%w[hook_video]))
      expect(page.css("iframe")).to(be_empty)
    end

    it "offers a file with its use and size, or the page that has it" do
      open("hand")
      plan = page.at_css("[data-download=plan]")
      expect(plan.css("a").pluck("href")).to(match([a_string_including("/calligraphy/plan-1a2b3c4d.pdf")]))
      expect(plan.text).to(include("0.4 MB", "A lesson plan."))

      open("clerical")
      book = page.at_css("[data-download=book]")
      expect(book.css("a").pluck("href")).to(eq(%w[https://example.org/book]))
    end

    it "explains a term of the section beside the dictionary" do
      open("brush")

      expect(page.at_css("#wash a[title='hair of two kinds']").text).to(include("兼毫", "mixed-hair brush"))
    end

    it "takes readings and meanings from the dictionary and skips a word it does not have" do
      create(
        :lexeme,
        kind: :word,
        text: "毛筆",
        readings: {"zhuyin" => "ㄇㄠˊ ㄅㄧˇ", "pinyin" => "máobǐ"},
        meanings: {"en" => "writing brush"}
      )

      open("words")

      expect(page.css("#brushes a").pluck("href")).to(eq(["/en/dict/#{ERB::Util.url_encode("毛筆")}"]))
      expect(page.at_css("#brushes a").text).to(include("máobǐ", "writing brush"))
    end

    it "joins the stroke names and the brush steps both ways" do
      open("strokes")
      expect(page.css("a").pluck("href")).to(include("/en/copybook#stroke-#{ERB::Util.url_encode("豎")}"))
      expect(page.at_css("#stroke-豎-懸針")).to(be_present)

      get("/en/copybook")
      links = page.css("article[data-stroke] a[href*='calligraphy']").pluck("href")
      expect(links.map { |link| CGI.unescape(link) }).to(
        eq(["/en/calligraphy/strokes#stroke-橫", "/en/calligraphy/strokes#stroke-豎-懸針"])
      )
    end
  end

  it "knows no other script" do
    get("/en/calligraphy/scripts/other")

    expect(response).to(have_http_status(:not_found))
  end
end
