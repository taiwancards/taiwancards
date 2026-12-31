# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Literary language lessons", :no_auth do
  let(:lessons) { Huayu::WenyanLessons.lessons }

  def page(path)
    get(path)
    response.parsed_body
  end

  def section_links(html) = html.css("a[href*='wenyan'], a[href*='old-chinese']")

  it "lists every lesson and marks the school texts that already have one" do
    html = page("/ru/wenyan")
    ready = lessons.select { |lesson| lesson.part == "school" }.map { |lesson| "/ru/wenyan/#{lesson.slug}" }

    expect(response).to(have_http_status(:ok))
    expect(html.css("main a[href^='/ru/wenyan/']").pluck("href").uniq).to(
      match_array(lessons.map { |lesson| "/ru/wenyan/#{lesson.slug}" })
    )
    expect(html.css(".wy-era a").pluck("href")).to(match_array(ready))
  end

  it "belongs to the Russian edition alone" do
    (Locales::ALL - %w[ru]).each do |locale|
      ["/#{locale}/wenyan", "/#{locale}/wenyan/#{lessons.first.slug}"].each do |path|
        get(path)

        expect(response).to(redirect_to("/#{locale}/chengyu"), path)
      end
    end
  end

  it "opens every lesson with a card for each word of its text" do
    lessons.each do |lesson|
      html = page("/ru/wenyan/#{lesson.slug}")
      cards = html.css("template[data-wenyan-text-target='card']").pluck("data-word")

      expect(response).to(have_http_status(:ok), lesson.slug)
      expect(html.text).not_to(include("ranslation missing"), lesson.slug)
      expect(html.css(".wy-old button").pluck("data-word").uniq).to(match_array(cards), lesson.slug)
      expect(html.css("[data-controller='course-task']").size).to(eq(lesson.tasks.size), lesson.slug)
    end
  end

  it "shows an ancient text without punctuation and an official letter as its form" do
    ancient = page("/ru/wenyan/shou-zhu-dai-tu").at_css(".wy-sheet")

    expect(ancient["data-material"]).to(eq("bamboo"))
    expect(ancient.text.strip).to(start_with("宋人有耕者田中有株兔走觸株"))
    expect(page("/ru/wenyan/gong-wen").at_css(".wy-letter").text).to(include("受文者：臺北市立動物園"))
  end

  it "asks for a pause exactly where the text has a mark" do
    lesson = Huayu::WenyanLessons.find("shou-zhu-dai-tu")
    html = page("/ru/wenyan/#{lesson.slug}")
    marked = html.css(".wy-char").map { |char| "#{char.text}#{"/" if char["data-pause"] == "true"}" }.join

    expect(marked).to(eq("宋人有耕者/田中有株/兔走觸株/折頸而死/因釋其耒而守株/冀復得兔/兔不可復得/而身為宋國笑/"))
  end

  it "answers 404 to an unknown lesson" do
    get("/ru/wenyan/nothing-here")

    expect(response).to(have_http_status(:not_found))
  end

  it "leads from an idiom to its lesson in the Russian edition alone" do
    create(:lexeme, kind: :word, text: "守株待兔", readings: {"zhuyin" => "ㄕㄡˇ ㄓㄨ ㄉㄞˋ ㄊㄨˋ", "pinyin" => "shǒu zhū dài tù"})
    path = "dict/#{CGI.escape("守株待兔")}"

    expect(page("/ru/#{path}").css("a[href='/ru/wenyan/shou-zhu-dai-tu']")).to(be_present)
    (Locales::ALL - %w[ru]).each { |locale| expect(section_links(page("/#{locale}/#{path}"))).to(be_empty, locale) }
  end

  it "never leads from an everyday word" do
    create(:lexeme, :character, text: "者", readings: {"zhuyin" => "ㄓㄜˇ", "pinyin" => "zhě"})
    create(:lexeme, kind: :word, text: "行李", readings: {"zhuyin" => "ㄒㄧㄥˊ ㄌㄧˇ", "pinyin" => "xíng lǐ"})

    %w[characters/者 dict/行李].each do |path|
      expect(section_links(page("/ru/#{path.split("/").map { |part| CGI.escape(part) }.join("/")}").at_css("main"))).to(
        be_empty,
        path
      )
    end
    expect(lessons.flat_map(&:teaches).select { |text| text.length == 1 }).to(be_empty)
  end

  it "stays out of the menu, the front page and the idioms of every other edition" do
    (Locales::ALL - %w[ru]).product(["", "/chengyu", "/hanzi", "/culture"]).each do |locale, path|
      expect(section_links(page("/#{locale}#{path}"))).to(be_empty, "/#{locale}#{path}")
    end
  end

  it "advertises no version in a language that has none" do
    %w[/wenyan /old-chinese /wenyan/shi-shuo].each do |path|
      links = page("/ru#{path}").css("link[rel='alternate'][hreflang]")

      expect(links.pluck("hreflang")).to(eq(%w[ru x-default]), path)
      expect(links.pluck("href").uniq).to(eq(["http://www.example.com/ru#{path}"]), path)
    end
    expect(page("/ru/chengyu").css("link[rel='alternate'][hreflang]").size).to(eq(Locales::ALL.size + 1))
  end

  it "writes nothing to the database, so an ancient text never becomes a word, a sentence or a card" do
    writes = []
    listener = -> (*, payload) { writes << payload[:sql] if payload[:sql].match?(/\A\s*(INSERT|UPDATE|DELETE)\b/i) }

    ActiveSupport::Notifications.subscribed(listener, "sql.active_record") do
      ["/ru/wenyan", *lessons.map { |lesson| "/ru/wenyan/#{lesson.slug}" }].each { |path| get(path) }
    end

    expect(writes).to(be_empty)
  end
end

RSpec.describe "Search beside the literary language", :no_auth do
  before { sign_in(create(:user, locale: "ru")) }

  it "finds words and never the lessons" do
    create(:lexeme, kind: :word, text: "守株待兔", readings: {"zhuyin" => "ㄕㄡˇ ㄓㄨ ㄉㄞˋ ㄊㄨˋ", "pinyin" => "shǒu zhū dài tù"})

    %w[守株待兔 文言文 вэньянь древнекитайский 師說 蒹葭].product(["", "&frame=search"]).each do |query, frame|
      get("/ru/search?q=#{CGI.escape(query)}#{frame}")
      scope = frame.empty? ? response.parsed_body.at_css("main") : response.parsed_body

      expect(response).to(have_http_status(:ok), query)
      expect(scope.css("a[href*='wenyan'], a[href*='old-chinese']")).to(be_empty, "#{query}#{frame}")
    end
  end
end
