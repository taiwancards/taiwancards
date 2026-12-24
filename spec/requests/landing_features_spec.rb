# frozen_string_literal: true

require "rails_helper"

RSpec.describe "everything the app can do, on the landing", :no_auth do
  let(:starts) { Site::Starts.new }

  def page_in(locale)
    get("/#{locale}")
    Nokogiri::HTML5(response.body)
  end

  it "lists the seven numbered sections with the live counts, in every language" do
    I18n.available_locales.each do |locale|
      inside = page_in(locale).at_css("#tools")

      expect(response).to(have_http_status(:ok), locale.to_s)
      expect(inside.css("[role=group]").pluck("id")).to(eq(FeaturesHelper::SECTIONS.keys.map(&:to_s)))
      expect(inside.css("nav a").pluck("href")).to(eq(FeaturesHelper::SECTIONS.keys.map { |key| "##{key}" }))
      expect(inside.css("dl dt").length).to(eq(FeaturesHelper::SECTIONS.values.sum(&:length)))

      text = inside.text
      %i[course grammar graded particles characters cangjie exams].each do |section|
        number = ActiveSupport::NumberHelper.number_to_delimited(starts.count(section), locale:).tr(" ", "\u00A0")
        expect(text).to(include(number), "#{locale} #{section}")
      end
    end
  end

  it "says what every section is for, in every language" do
    I18n.available_locales.each do |locale|
      FeaturesHelper::SECTIONS.each_key do |key|
        expect(I18n.t("features.sections.#{key}.lede", locale:)).to(be_present, "#{locale} #{key}")
      end
    end
  end

  it "gives five reasons to trust it, each said once, in every language" do
    I18n.available_locales.each do |locale|
      page = page_in(locale)
      titles = FeaturesHelper::TRUST.map { |item| I18n.t("features.trust.items.#{item}.title", locale:) }

      expect(titles.uniq.length).to(eq(5), locale.to_s)
      titles.each { |title| expect(page.text.scan(title).length).to(eq(1), "#{locale} #{title}") }
      expect(page.at_css("section[aria-labelledby=trust-heading] a")["href"]).to(end_with("/licenses"))
    end
  end

  it "declines the Russian counts" do
    lessons = -> (count) { I18n.t("features.sections.course.items.course.body", count:, number: count, locale: :ru) }
    characters = -> (count) {
      I18n.t("features.sections.writing.items.strokes.body", count:, number: count, locale: :ru)
    }

    expect([1, 3, 5, 144].map { |count| lessons.call(count).split(" ", 3).first(2).join(" ") }).to(
      eq(["1 урок", "3 урока", "5 уроков", "144 урока"])
    )
    expect(lessons.call(219)).to(start_with("219 уроков от нуля до B1. "))
    expect(characters.call(21)).to(include("для 21 иероглифа."))
    expect(characters.call(6063)).to(include("для 6063 иероглифов."))
  end

  it "never says that a machine prepared a text, in any language" do
    words = /machine|maschinell|(?<!nhà )máy|mesin|機械|машин/i

    I18n.available_locales.each do |locale|
      expect(page_in(locale).at_css("main").text).not_to(match(words), locale.to_s)
    end
  end

  it "marks the Mandarin examples and the numerals as Mandarin" do
    marked = page_in(:en).css("#tools [lang='zh-TW']").map(&:text)

    expect(marked).to(include(*FeaturesHelper::NUMERALS, "大冰美", "萊爾富", "載具"))
  end

  it "signs off with a link to the author" do
    signature = page_in(:ru).at_css("main a[href='#{FeaturesHelper::AUTHOR_URL}']")

    expect(signature.text).to(eq("丁丹旭"))
    expect(signature["lang"]).to(eq("zh-Hant"))
    expect(signature["rel"]).to(eq("noopener"))
    expect(signature["target"]).to(eq("_blank"))
  end

  it "has no page of its own" do
    get("/en/features")

    expect(response).to(have_http_status(:not_found))
  end
end
