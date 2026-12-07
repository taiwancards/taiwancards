# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Telling a test account that its recordings are kept" do
  let(:lexeme) do
    create(:lexeme, kind: :character, text: "馬", readings: {"pinyin" => "mǎ", "zhuyin" => "ㄇㄚˇ"})
  end

  def practise_as(user)
    sign_in(user)
    deck = Collection.create!(user:, name: "Deck", kind: :manual)
    deck.add_lexemes([lexeme.id])
    get("/en/pronunciation", params: {collection_id: deck.id})
    expect(response).to(have_http_status(:ok))
    expect(page.at_css("[data-pronunciation-target='record']")).to(be_present)
  end

  def page = Nokogiri::HTML5(response.body)

  it "says so next to the record button on a keeping account" do
    practise_as(create(:user, restricted_content: true))

    note = page.at_css("#keeping-recordings")
    expect(note).to(be_present)
    expect(note.text.strip).to(eq(I18n.t("pronunciation.keeping", locale: :en)))
    expect(note["class"]).to(include("text-muted-foreground"))
  end

  it "says nothing on an ordinary account" do
    practise_as(create(:user))

    expect(page.at_css("#keeping-recordings")).to(be_nil)
    expect(response.body).not_to(include(I18n.t("pronunciation.keeping", locale: :en)))
  end
end
