# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Pointer entries" do
  def pointer(text, equivalents, share, zhuyin: "ㄋㄚˇㄦ", pinyin: "nǎr")
    Lexeme.create!(
      kind: :pointer,
      text:,
      readings: {"zhuyin" => zhuyin, "pinyin" => pinyin},
      data: {"equivalents" => equivalents, "share" => share}
    )
  end

  it "shows the reading, the measured mark and the Taiwanese equivalent at once" do
    create(
      :lexeme,
      kind: :word,
      text: "哪裡",
      readings: {"zhuyin" => "ㄋㄚˇ ㄌㄧˇ", "pinyin" => "nǎlǐ"},
      meanings: {"en" => "where"}
    )
    pointer("哪兒", %w[哪裡], 8.46)

    get("/en/dict/#{CGI.escape("哪兒")}")

    expect(response).to(have_http_status(:ok))
    page = Nokogiri::HTML(response.body)
    expect(page.at_css("h1").text).to(include("哪兒"))
    expect(page.at_css(".zhuyin").text).to(eq("ㄋㄚˇㄦ"))
    expect(page.text).to(include("哪兒 is rarely used in Taiwan."))
    expect(page.text).to(include("In Taiwan people say"))
    expect(page.at_css("a[href='/en/dict/#{CGI.escape("哪裡")}']").text).to(include("where"))
  end

  it "words the mark by the measured share" do
    read_in("ru")
    create(:lexeme, kind: :word, text: "一點", meanings: {"ru" => "немного"})
    pointer("一點兒", %w[一點], 1.03, zhuyin: "ㄧ ㄉㄧㄢˇㄦ", pinyin: "yī diǎnr")

    get("/ru/dict/#{CGI.escape("一點兒")}")

    expect(response.body).to(include("в Тайване почти не употребляется"))
  end

  it "keeps the Mandarin spelling apart in the Japanese edition" do
    read_in("ja")
    create(:lexeme, :character, text: "邊", meanings: {"en" => "side"})
    pointer("邊兒", %w[邊], 0.04, zhuyin: "ㄅㄧㄢㄦ", pinyin: "biānr")

    get("/ja/dict/#{CGI.escape("邊兒")}")

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(match(/<span lang="zh-TW">邊兒<\/span>は台湾ではほとんど使われません/))
    expect(response.body).to(include("/ja/characters/#{CGI.escape("邊")}"))
  end

  it "names the pointer form on the page of the word it points to" do
    create(:lexeme, kind: :word, text: "聊天", meanings: {"en" => "to chat"})
    pointer("聊天兒", %w[聊天], 0.0, zhuyin: "ㄌㄧㄠˊ ㄊㄧㄢㄦ", pinyin: "liáotiānr")

    get("/en/dict/#{CGI.escape("聊天")}")

    expect(response.body).to(include("is almost never used in Taiwan."))
    expect(response.body).to(include("/en/dict/#{CGI.escape("聊天兒")}"))
  end

  it "sends a variant spelling to the entry written the Taiwan way" do
    create(:lexeme, kind: :word, text: "裡頭", meanings: {"en" => "inside"})

    get("/en/dict/#{CGI.escape("裏頭")}")

    expect(response).to(redirect_to("/en/dict/#{CGI.escape("裡頭")}"))
  end

  it "answers not found for an erhua spelling that is no pointer" do
    create(:lexeme, kind: :word, text: "孫", meanings: {"en" => "grandchild"})

    get("/en/dict/#{CGI.escape("孫兒")}")

    expect(response).to(have_http_status(:not_found))
  end

  it "is found by its text and its reading" do
    pointer("一半兒", %w[一半], 0.0, zhuyin: "ㄧ ㄅㄢˋㄦ", pinyin: "yībànr")

    exact = Lexemes::Search.new(user: nil).call("一半兒").results
    expect(exact.map { |result| [result.lexeme.text, result.tier] }).to(include(["一半兒", Lexemes::Search::EXACT]))
  end
end
