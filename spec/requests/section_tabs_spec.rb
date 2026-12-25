# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Section tabs" do
  def page = Nokogiri::HTML(response.body)

  def strip(label) = page.at_css("main nav[aria-label='#{label}']")

  def sections
    {
      I18n.t("nav.zhuyin") => [practice_zhuyin_path, zhuyin_training_path, practice_drill_path, syllables_path],
      I18n.t("nav.tones") => [tones_path, tones_drill_path],
      I18n.t("nav.writing") => [writing_path, copybook_path, copybook_sheet_path, hanzi_path],
      I18n.t("nav.cangjie_book") => [cangjie_lessons_path, cangjie_path]
    }
  end

  before { sign_in(create(:user)) }

  it "shows the same strip on every page of a section, with the page marked current" do
    sections.each do |label, paths|
      paths.each do |path|
        get(path)

        expect(response).to(have_http_status(:ok), path)
        tabs = strip(label)
        expect(tabs.css("a").pluck("href")).to(eq(paths), path)
        expect(tabs.css("a[aria-current='page']").pluck("href")).to(eq([path]), path)
      end
    end
  end

  it "marks the open page and its group in the header" do
    {
      zhuyin_training_path => "speech",
      tones_drill_path => "speech",
      hanzi_path => "writing",
      cangjie_path => "writing",
      study_plan_path => "study"
    }.each do |path, group|
      get(path)
      follow_redirect! if response.redirect?

      header = page.at_css("nav.sticky")
      active = header.css("button").select { |button| button["class"].include?("border-primary") }
      expect(active.map { |button| button.text.strip }).to(eq([I18n.t("nav.menu.groups.#{group}")]), path)
    end

    get(cangjie_path)
    current = page.css("nav.sticky [data-menu-target='panel'] a").select { |link|
      link["class"].include?("bg-muted text")
    }
    expect(current.pluck("href")).to(eq([cangjie_path]))
  end

  it "keeps the strip off pages that are not part of a section" do
    get(dict_path)

    expect(page.css("main nav[aria-label]").map { |nav| nav["aria-label"] }).not_to(include(*sections.keys))
  end

  it "drops the cross links the strip replaces" do
    get(tones_drill_path)
    expect(page.css("main a[href='#{tones_path}']").size).to(eq(1))

    get(cangjie_path)
    expect(page.css("main a[href='#{cangjie_lessons_path}']").size).to(eq(1))

    get(cangjie_lessons_path)
    expect(page.css("main a[href='#{cangjie_path}']").size).to(eq(1))
  end

  it "lists every page of a section on the More screen" do
    get(menu_path)

    expect(page.css("main a").pluck("href")).to(include(*sections.values.flatten))
  end
end
