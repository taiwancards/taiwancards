# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Confusable words" do
  let(:pair) { Huayu::WordPairs.find("hui-neng-keyi") }

  it "lists the sets by level for a guest and lets the edge cache them", :no_auth do
    get("/ru/pairs")

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include(pair.title))
    expect(response.body).to(include("id=\"a1\""))
    expect(response.headers["Cache-Control"]).to(include("public"))
  end

  it "shows the rule, the uses, the mistakes and the exercises of a set", :no_auth do
    get("/en/pairs/#{pair.slug}")

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include(ERB::Util.html_escape(pair.rule(:en))))
    expect(Nokogiri::HTML(response.body).text).to(include(pair.mistakes.first.right))
    expect(Nokogiri::HTML(response.body).css("[data-controller~='course-quiz']")).not_to(be_empty)
    expect(response.body).not_to(include("<form"))
  end

  it "answers 404 for a set that does not exist", :no_auth do
    get("/en/pairs/nothing-here")

    expect(response).to(have_http_status(:not_found))
  end

  it "leads from a set to the course and the grammar, and back", :no_auth do
    home = Huayu::WordPairCourse.entries_for(pair).map(&:lesson)
    shown_in = home.find { |lesson| Huayu::WordPairCourse.for_lesson(lesson).include?(pair) }

    get("/en/pairs/#{pair.slug}")
    expect(response.body).to(include("/en/course/#{home.first.slug}", "/en/grammar/hui-neng-keyi"))

    get("/en/course/#{shown_in.slug}")
    expect(response.body).to(include("/en/pairs/#{pair.slug}"))

    get("/en/grammar/hui-neng-keyi")
    expect(response.body).to(include("/en/pairs/#{pair.slug}"))
  end

  it "links a word of the set to the dictionary only when it has an entry", :no_auth do
    create(:lexeme, kind: :word, text: "可以", meanings: {"en" => "can"})

    get("/en/pairs/#{pair.slug}")

    expect(response.body).to(include("/en/dict/#{CGI.escape("可以")}"))
    expect(response.body).not_to(include("/en/dict/#{CGI.escape("能")}"))
  end

  it "colors the part that differs between the words, in the characters, the zhuyin and the pinyin", :no_auth do
    get("/en/pairs/qubing-weibing-shaobing")

    page = Nokogiri::HTML(response.body)
    marked = page.css("ruby.text-brand .base").map(&:text)
    expect(marked).to(eq(%w[去 微 少]))
    expect(page.css(".py-line span.text-brand").map(&:text)).to(eq(%w[qù wéi shǎo]))
  end

  it "colors only the reading when the words differ by tone alone", :no_auth do
    get("/en/pairs/mai-mai")

    page = Nokogiri::HTML(response.body)
    expect(page.css("ruby.text-brand")).to(be_empty)
    expect(page.css("ruby[class*='--zy-color'] .base").map(&:text)).to(eq(%w[買 賣]))
    expect(page.css(".py-line span.text-brand").map(&:text)).to(eq(%w[mǎi mài]))
  end
end
