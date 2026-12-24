# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Character fonts" do
  def page = Nokogiri::HTML5(response.body)

  def stylesheets = page.css("head link[rel='stylesheet']").map { |link| link["href"] }

  def stored_font_url = page.at_css("[data-controller='stored-font']")["data-stored-font-url-value"]

  def choose(font) = patch(profile_path, params: {tab: "fonts", user: {han_font: font}})

  it "keeps guests on the default font without a button", :no_auth do
    get(dict_path)

    expect(page.at_css("html")["data-han-font"]).to(be_nil)
    expect(page.at_css("header a[href*='/profile/fonts']")).to(be_nil)
    expect(stylesheets.grep(/_faces/)).to(all(match(/kai_faces/)))
    expect(stored_font_url).to(be_nil)
  end

  it "sends guests from the font page to sign in", :no_auth do
    get(profile_fonts_path)

    expect(response).to(have_http_status(:redirect))
  end

  it "links the header button of a signed-in reader to the font page" do
    get(profile_path)

    expect(page.at_css("header a[href$='/profile/fonts']")["aria-label"]).to(eq(I18n.t("nav.han_font")))
    expect(stored_font_url).to(end_with("/profile"))
  end

  it "lists every font with its sample and maker and marks the chosen one" do
    get(profile_fonts_path)

    Fonts::Registry.all.each do |font|
      text = page.at_css("#font-#{font.id}").text
      expect(text).to(include(font.name, font.latin, font.maker, font.text(:seen), font.text(:suits)))
      expect(text.include?(I18n.t("han_fonts.recommended"))).to(be(font.recommended?))
      expect(text.include?(I18n.t("han_fonts.chosen"))).to(be(font.default?))
    end

    expect(page.text).to(include(I18n.t("han_fonts.categories.beauty.note")))
    expect(stylesheets.grep(/iansui|sans_faces|moe_li/)).to(be_empty)
  end

  it "shows a whole font as a picture and downloads the file only on demand" do
    get(profile_fonts_path)

    font = Fonts::Registry.find("moe_li")
    card = page.at_css("#font-moe_li")
    form = card.at_css("form[data-controller='font-download']")

    expect(card.at_css("img")["src"]).to(match(/moe_li-\h+\.svg/))
    expect(form["data-font-download-url-value"]).to(eq(font.url))
    expect(form.at_css("button").text).to(include("5.1 MB"))
    expect(page.at_css("head").to_html).not_to(include(font.file))
  end

  it "saves the choice and renders it on the server" do
    choose("iansui")

    expect(response).to(redirect_to(profile_fonts_path))
    expect(current_user.reload.han_font).to(eq("iansui"))

    get(profile_path)
    expect(page.at_css("html")["data-han-font"]).to(eq("iansui"))
    expect(stylesheets).to(include(match(/iansui_faces/)))
    expect(stored_font_url).to(be_nil)
  end

  it "goes back to the default font" do
    current_user.update!(han_font: "taipei_sans")

    choose("tw_kai")
    get(profile_path)

    expect(page.at_css("html")["data-han-font"]).to(be_nil)
    expect(stylesheets.grep(/sans_faces/)).to(be_empty)
  end

  it "refuses an unknown font" do
    choose("comic")

    expect(response).to(have_http_status(:unprocessable_content))
    expect(page.at_css("html")["data-han-font"]).to(be_nil)
    expect(current_user.reload.han_font).to(eq("tw_kai"))
  end

  it "shows the default for a stored font that is no longer offered and still saves the profile" do
    current_user.update_columns(han_font: "gone")

    get(profile_fonts_path)
    expect(page.at_css("html")["data-han-font"]).to(be_nil)
    expect(page.at_css("#font-tw_kai").text).to(include(I18n.t("han_fonts.chosen")))

    expect(current_user.reload.update(name: "Renamed")).to(be(true))
  end

  it "keeps the practice sheets and writing pages in TW-Kai whatever the reader chose" do
    current_user.update!(han_font: "iansui")

    [writing_path, copybook_path, copybook_sheet_path, handwriting_path, tbcl_characters_path(1)].each do |path|
      get(path)
      expect(page.at_css("main .han-model")).to(be_present, path)
    end

    css = Rails.root.join("app/assets/tailwind/application.css").read
    expect(css).to(match(/\.han-model \{\s*--font-han: "TW Kai";/))
  end
end
