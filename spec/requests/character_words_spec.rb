# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Words on a character page" do
  let!(:character) { glyph("凝", "níng") }

  def glyph(text, *pinyin)
    readings = pinyin.map { |reading| {"pinyin" => reading, "zhuyin" => "ㄋ"} }
    create(:lexeme, :character, text:, readings: readings.first, data: {"readings" => readings})
  end

  def word(text, score, reading: "níng", child: character, **)
    create(:lexeme, kind: :word, text:, score:, **).tap do |lexeme|
      LexemeLink.create!(parent: lexeme, child:, position: text.index(child.text), reading:)
    end
  end

  def words = response.parsed_body.css("a[href*='/dict/'] span[lang=zh-TW].text-lg").map(&:text)

  def tabs = response.parsed_body.css("nav a[href*='/words?']").map { |link| link.text.squish }

  def show = get(character_path(text: "凝", locale: :en))

  def part(text = "凝", headers: {}, **)
    get(character_words_path(text:, locale: :en), params: {reading: "0", **}, headers:)
  end

  it "lists a short set at once, easiest first, without tabs or a button" do
    word("凝固", 500)
    word("混凝土", 400)
    word("凝聚", 100)
    word("冷凝", nil)

    show

    expect(words).to(eq(%w[凝聚 混凝土 凝固 冷凝]))
    expect(tabs).to(be_empty)
    expect(response.body).not_to(include("characters/%E5%87%9D/words"))
  end

  it "puts words known to be in use before easier ones nobody was seen using" do
    word("第九凝血因子", 1)
    word("凝聚", 300, data: {"freq_rank" => 5_181})
    word("凝視", 200, data: {"freq_rank" => 7_584})
    word("凝滯", 100, data: {"freq_rank" => 99_000})
    word("凝固", 400, data: {"tbcl_grade" => "6"})

    show

    expect(words).to(eq(%w[凝視 凝聚 凝固 第九凝血因子 凝滯]))
  end

  context "with more words than fit" do
    before do
      45.times { |index| word("凝#{(0x4E00 + index).chr("UTF-8")}", index + 1) }
      word("混凝土", 0.1)
      word("冷凝", 0.2)
      word("凝凝", 0.3)
    end

    it "puts ten on the page, counts every place and says how many are left" do
      show

      expect(words.size).to(eq(10))
      expect(words.first(4)).to(eq(%w[混凝土 冷凝 凝凝 凝一]))
      expect(tabs).to(eq(["All 48", "At the start 46", "In the middle 1", "At the end 2"]))
      expect(response.body).to(include("Load more words (38)"))
    end

    it "serves each place on its own" do
      part(place: "middle")
      expect(words).to(eq(%w[混凝土]))

      part(place: "end")
      expect(words).to(eq(%w[冷凝 凝凝]))

      part(place: "start")
      expect(words.first).to(eq("凝凝"))
      expect(response.body).to(include("id=\"words-0\"", "Load more words (36)"))
    end

    it "continues where the first ten stopped and never repeats a word" do
      show
      seen = words
      part(page: 2)
      expect(response.body).to(include("id=\"words-0-all-2\"", "Load more words (8)"))
      seen += words
      part(page: 3)
      seen += words

      expect(seen.size).to(eq(48))
      expect(seen.uniq.size).to(eq(48))
      expect(response.body).not_to(include("Load more words"))
    end

    it "lets the edge keep a guest's part, without a layout and out of search", :no_auth do
      part(place: "end", headers: {"Turbo-Frame" => "words-0"})

      expect(response.headers["Cache-Control"]).to(include("public", "s-maxage"))
      expect(response.headers["X-Robots-Tag"]).to(eq("noindex"))
      expect(response.body).not_to(include("<html"))
    end
  end

  it "keeps the words of each reading apart and the undecided ones last" do
    zhang = glyph("長", "zhǎng", "cháng")
    word("校長", 2, child: zhang, reading: "zhǎng")
    word("長短", 1, child: zhang, reading: "cháng")
    word("長長", 3, child: zhang, reading: nil)

    part("長", reading: "0")
    expect(words).to(eq(%w[校長]))
    part("長", reading: "1")
    expect(words).to(eq(%w[長短]))
    part("長", reading: "rest")
    expect(words).to(eq(%w[長長]))
  end

  it "hides restricted words from a guest", :no_auth do
    word("凝固", 1, restricted: true)
    word("凝聚", 2)

    show

    expect(words).to(eq(%w[凝聚]))
  end

  it "answers 404 to an unknown character or reading" do
    part("凝", reading: "7")
    expect(response).to(have_http_status(:not_found))

    part("龘", reading: "0")
    expect(response).to(have_http_status(:not_found))
  end
end
