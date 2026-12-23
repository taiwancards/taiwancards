# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Sino-Vietnamese reading of a character", :no_auth do
  let!(:chang) do
    create(:lexeme, :character, text: "長", readings: {"pinyin" => "cháng", "zhuyin" => "ㄔㄤˊ"}, data: {})
  end

  let!(:da) {
    create(:lexeme, :character, text: "大", readings: {"pinyin" => "dà", "zhuyin" => "ㄉㄚˋ"}, data: {})
  }
  let!(:word) do
    create(:lexeme, kind: :word, text: "長大", readings: {"pinyin" => "zhǎngdà", "zhuyin" => "ㄓㄤˇ ㄉㄚˋ"})
  end

  before do
    LexemeLink.create!(parent: word, child: chang, position: 0)
    LexemeLink.create!(parent: word, child: da, position: 1)
  end

  def readings = Nokogiri::HTML(response.body).css("[data-han-viet]").map { |node| node.text.squish }

  it "stands on the character page, both readings where there are two" do
    get("/vi/characters/#{CGI.escape("長")}")

    expect(readings).to(eq(["Âm Hán Việt: trường / trưởng"]))
  end

  it "stands beside each component of a word and is never joined into one line" do
    get("/vi/dict/#{CGI.escape("長大")}")

    expect(readings).to(eq(["Âm Hán Việt: trường / trưởng", "Âm Hán Việt: đại"]))
    expect(response.body).to(include(I18n.t("han_viet.hint", locale: :vi)))
  end

  it "is absent for readers of other languages" do
    %w[en ja].each do |locale|
      get("/#{locale}/dict/#{CGI.escape("長大")}")
      expect(readings).to(be_empty, locale)
    end
  end
end
