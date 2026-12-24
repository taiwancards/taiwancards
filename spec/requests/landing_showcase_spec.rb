# frozen_string_literal: true

require "rails_helper"

RSpec.describe "the words of Taiwan on the landing", :no_auth do
  before do
    Site::Counts.reset!
    Huayu::TextAnalyzer.reset_vocabulary!
    %w[雪隧 宜蘭 好康 臺鐵 便當店 敲碗 臺積電 媽祖 運將].each { |text| create(:lexeme, text:) }
  end

  after do
    Site::Counts.reset!
    Huayu::TextAnalyzer.reset_vocabulary!
  end

  def section_in(locale)
    get("/#{locale}")
    Nokogiri::HTML5(response.body).at_css("section[aria-labelledby=showcase-heading]")
  end

  def entry_path_of(text, locale) = "/#{locale}/dict/#{ERB::Util.url_encode(text)}"

  it "stands right after the first screen, in every language" do
    I18n.available_locales.each do |locale|
      section = section_in(locale)

      expect(response).to(have_http_status(:ok), locale.to_s)
      expect(section.parent.css("> section").index(section)).to(eq(1), locale.to_s)
      expect(section.at_css("h2").text).to(eq(I18n.t("features.showcase.heading", locale:)))
      expect(section.text).to(include(*I18n.t("features.showcase.closing", locale:).values))
    end
  end

  it "links every known word of the passages and of the tiles to its entry" do
    hrefs = section_in(:en).css("a").pluck("href")

    expect(hrefs).to(
      include(
        *%w[雪隧 宜蘭 好康 臺鐵 便當店 敲碗 臺積電 媽祖 運將].map { |text|
          entry_path_of(text, :en)
        }
      )
    )
  end

  it "leaves out words that have no entry" do
    expect(section_in(:en).css("li").text).not_to(include("天崩開局"))
  end

  it "offers the passages as radio buttons with the first one chosen, in every language" do
    I18n.available_locales.each do |locale|
      section = section_in(locale)
      radios = section.css("fieldset input[type=radio][name=showcase]")

      expect(radios.pluck("value")).to(eq(Site::Showcase::PASSAGES.map(&:key)), locale.to_s)
      expect(radios.map { |radio| radio.key?("checked") }).to(eq([true, *[false] * (radios.length - 1)]))
      expect(section.css("fieldset label").map { |label| label.text.strip }).to(
        eq(
          Site::Showcase::PASSAGES.map { |passage| I18n.t("features.showcase.passages.#{passage.key}.label", locale:) }
        )
      )
    end
  end

  it "explains the marked words that have an entry, each once" do
    terms = section_in(:en).css("dt > span[lang=zh-TW]").map(&:text)

    expect(terms).to(eq(%w[雪隧 宜蘭 好康 臺鐵 便當店 敲碗 臺積電]))
  end

  it "has a kind and a gloss for every marked word, in every language" do
    I18n.available_locales.each do |locale|
      Site::Showcase::PASSAGES.flat_map { |passage| passage.kinds.to_a }.each do |word, kind|
        expect(I18n.exists?("features.showcase.kinds.#{kind}", locale)).to(be(true), "#{locale} #{kind}")
        expect(I18n.exists?("features.showcase.glosses.#{word}", locale)).to(be(true), "#{locale} #{word}")
      end
    end
  end

  it "keeps the final numbers and every passage in the page, for a visitor without scripts" do
    section = section_in(:en)
    counts = Nokogiri::HTML5(response.body).css("[data-motion-count]").map(&:text)

    expect(section.css("[data-motion-passage]").length).to(eq(Site::Showcase::PASSAGES.length))
    expect(section.css("[data-motion-passage][hidden], [data-motion-passage][inert]")).to(be_empty)
    expect(counts).to(include(Site::Counts.fetch.fetch(:words).to_s))
  end

  it "names the pause button in every language" do
    I18n.available_locales.each do |locale|
      toggle = section_in(locale).at_css("button[data-motion-toggle]")

      expect(toggle["aria-label"]).to(eq(I18n.t("features.showcase.pause", locale:)))
      expect(toggle["data-play"]).to(eq(I18n.t("features.showcase.play", locale:)))
    end
  end
end
