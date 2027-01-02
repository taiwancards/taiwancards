# frozen_string_literal: true

require "rails_helper"

RSpec.describe NavHelper do
  def as(user)
    helper.define_singleton_method(:current_user) { user }
    helper
  end

  def group(nav, id) = nav.find { |entry| entry[:id] == id }

  def item_paths(nav, id) = group(nav, id)[:items].map(&:path)

  def every_path(nav) = nav.flat_map { |entry| entry[:items].flat_map(&:paths) }

  let(:learner) { build(:user, prefs: {"goal" => nil}) }

  before { use_calligraphy({}) }

  it "lays the pages out in nine groups and leaves the day screen to the phone tabs" do
    groups = %w[study sounds dictionary grammar practice writing exams taiwan profile]

    expect(as(learner).language_nav.pluck(:id)).to(eq(groups))
    expect(as(nil).language_nav.pluck(:id)).to(eq(groups - ["profile"]))
    expect(every_path(as(learner).language_nav)).not_to(include(desk_path))
  end

  it "keeps the study group in one order whatever the goal" do
    [nil, "tocfl", "guided", "classes"].each do |goal|
      nav = as(build(:user, prefs: {"goal" => goal})).language_nav

      expect(item_paths(nav, "study")).to(eq([desks_path, course_path, placement_path, triage_path]), goal.inspect)
    end
  end

  it "offers a guest only what works without an account" do
    nav = as(nil).language_nav

    expect(group(nav, "study")[:label]).to(eq(I18n.t("nav.menu.groups.study_guest")))
    expect(item_paths(nav, "study")).to(eq([course_path, placement_path]))
    expect(item_paths(nav, "practice")).not_to(include(reader_path, new_scan_path))
    expect(every_path(nav)).not_to(
      include(study_plan_path, new_scan_path, reader_path, desks_path, triage_path, profile_path, progress_path)
    )
  end

  it "adds the owner-only pages to the end of the study group" do
    expect(item_paths(as(learner).language_nav, "study")).not_to(include(textbook_path))
    nav = as(build(:user, restricted_content: true)).language_nav

    expect(item_paths(nav, "study").last(3)).to(eq([textbook_path, textbook_phrases_path, stories_path]))
  end

  it "orders the dictionary from the radical up to the sentence and puts the trainers beside their theory" do
    nav = as(learner).language_nav

    expect(item_paths(nav, "dictionary").first(6)).to(
      eq([radicals_path, characters_path, tbcl_characters_path(id: 1), handwriting_path, dict_path, sentences_path])
    )
    expect(item_paths(nav, "sounds")).to(
      eq(
        [
          practice_zhuyin_path,
          syllables_path,
          graded_series_path(level: "zhuyin"),
          zhuyin_training_path,
          practice_drill_path,
          practice_typing_path,
          tones_path,
          tones_drill_path
        ]
      )
    )
    expect(item_paths(nav, "exams")).to(
      eq([exams_path, study_plan_path, tocfl_exam_path, tocfl_levels_path, tbcl_levels_path, naturalization_path])
    )
    expect(item_paths(nav, "profile")).to(eq([progress_path, mistakes_path, profile_path, edit_settings_path]))
  end

  it "lists every page exactly once across the groups" do
    [nil, learner, build(:user, restricted_content: true)].each do |user|
      Locales::ALL.each do |locale|
        I18n.with_locale(locale) do
          paths = every_path(as(user).language_nav)

          expect(paths.tally.select { |_path, count| count > 1 }).to(be_empty, "#{locale} #{user.inspect}")
        end
      end
    end
  end

  it "points the character tables at the first level and keeps the group lit on the others" do
    [nil, learner].each do |user|
      item = group(as(user).language_nav, "dictionary")[:items].find { |entry|
        entry.path == tbcl_characters_path(id: 1)
      }

      expect(item.label).to(eq(I18n.t("nav.menu.items.character_sheets")))
      expect(item.inner).to(eq((Huayu::CharacterSheet.levels - [1]).map { |level| tbcl_characters_path(id: level) }))
    end
  end

  it "names every line of a group differently in every language, in the menu and in the dropdown" do
    Locales::ALL.each do |locale|
      I18n.with_locale(locale) do
        as(build(:user, restricted_content: true)).language_nav.each do |entry|
          labels = entry[:items].map(&:label)

          expect(labels.uniq).to(eq(labels), "#{locale} #{entry[:id]}")
          expect(labels.join).not_to(include("ranslation missing"), "#{locale} #{entry[:id]}")
          entry[:sections].each do |section|
            shorts = section.items.map(&:short)
            expect(shorts.uniq).to(eq(shorts), "#{locale} #{entry[:id]} #{section.label}")
            expect(shorts).to(eq(section.items.map(&:label)), "#{locale} #{entry[:id]}") if section.label.nil?
          end
        end
      end
    end
  end

  it "shows the comparison with kanji only in the Japanese edition" do
    expect(every_path(as(learner).language_nav)).not_to(include(kanji_path))
    I18n.with_locale(:ja) { expect(item_paths(as(learner).language_nav, "dictionary")).to(include(kanji_path)) }
  end

  it "closes the Taiwan group with the other languages, the oldest one in the Russian edition alone" do
    section = -> (locale) { I18n.with_locale(locale) { group(as(learner).language_nav, "taiwan")[:sections].last } }

    expect(section.call(:ru).label).to(eq(I18n.t("nav.menu.headings.other_languages", locale: :ru)))
    expect(section.call(:ru).items.map(&:path)).to(eq([wenyan_path, old_chinese_path]))
    (Locales::ALL - %w[ru]).each { |locale| expect(section.call(locale).items.map(&:path)).to(eq([wenyan_path])) }
  end

  it "offers calligraphy once there is something to read, with a tab for each page that has it" do
    expect(every_path(as(nil).language_nav)).not_to(include(calligraphy_path))
    use_calligraphy(calligraphy_fixture.except("works"))
    item = group(as(nil).language_nav, "writing")[:items].find { |entry| entry.path == calligraphy_path }

    expect(item.tabs.map(&:path)).to(include(calligraphy_path, calligraphy_brush_path))
    expect(item.tabs.map(&:path)).not_to(include(calligraphy_works_path))
    item.tabs.each { |tab| expect(helper.nav_item_lede(tab.path)).to(be_present, tab.path) }
  end

  it "keeps the day screen pinnable on the phone and every pinnable page in one place" do
    catalog = as(learner).mobile_tab_catalog

    expect(catalog.fetch(desk_path)).to(eq([:desk, I18n.t("nav.menu.items.today")]))
    expect(helper.default_mobile_tabs.first).to(eq(desk_path))
    expect(helper.mobile_tabs.first.last).to(eq(desk_path))
    pinned = helper.mobile_tab_groups.flat_map { |_label, entries| entries.map(&:first) }
    expect(pinned.first).to(eq(desk_path))
    expect(pinned.uniq).to(eq(pinned))
    expect(as(nil).mobile_tab_catalog).not_to(include(desk_path))
  end

  it "keeps every page that could be pinned before the regrouping" do
    old_pinnable = [
      course_path,
      desk_path,
      desks_path,
      reader_path,
      graded_path,
      placement_path,
      study_plan_path,
      triage_path,
      exams_path,
      textbook_path,
      textbook_phrases_path,
      stories_path,
      radicals_path,
      characters_path,
      dict_path,
      sentences_path,
      chengyu_path,
      liangci_path,
      zhuci_path,
      tbcl_levels_path,
      tocfl_levels_path,
      practice_zhuyin_path,
      syllables_path,
      tones_path,
      hanzi_path,
      cangjie_lessons_path,
      practice_numbers_path,
      grammar_path,
      word_pairs_path,
      variants_path,
      names_path,
      zhuyin_training_path,
      practice_drill_path,
      tones_drill_path,
      pronunciation_path,
      writing_path,
      practice_typing_path,
      practice_dictation_path,
      cangjie_path,
      everyday_path,
      phrases_path,
      notices_path,
      laws_path,
      map_path,
      metro_path,
      calendar_path,
      festivals_path,
      medicine_path,
      culture_path,
      games_path,
      profile_path,
      progress_path,
      edit_settings_path
    ]
    owner = build(:user, restricted_content: true)

    expect(old_pinnable - as(owner).mobile_tab_catalog.keys).to(be_empty)
    expect(old_pinnable - as(owner).mobile_tab_groups.flat_map { |_label, entries| entries.map(&:first) }).to(be_empty)
    I18n.with_locale(:ja) { expect(as(owner).mobile_tab_catalog).to(include(kanji_path)) }
  end

  it "names a pinned page as the menu does" do
    catalog = as(learner).mobile_tab_catalog

    expect(catalog.fetch(zhuyin_training_path).last).to(eq(I18n.t("nav.menu.items.zhuyin_trainer")))
    expect(catalog.fetch(copybook_sheet_path).last).to(eq(I18n.t("nav.menu.items.copybook_sheet")))
    expect(catalog.fetch(cangjie_path).last).to(eq(I18n.t("nav.menu.items.cangjie")))
  end

  it "keeps the bottom-tab and lede lookups resolving for the pages that moved" do
    moved = [
      practice_zhuyin_path,
      zhuyin_training_path,
      practice_drill_path,
      syllables_path,
      tones_path,
      tones_drill_path,
      writing_path,
      copybook_path,
      hanzi_path,
      cangjie_lessons_path,
      cangjie_path,
      tocfl_exam_path
    ]

    expect(moved - as(learner).mobile_tab_catalog.keys).to(be_empty)
    moved.each do |path|
      expect(helper.nav_item_lede(path)).to(be_present, path)
      expect(I18n.exists?("nav.tab.#{helper.nav_item_key(path)}")).to(be(true), path)
    end
  end

  it "marks a group recommended through any of its pages" do
    guided = create(:user, prefs: {"goal" => "guided", "level" => "0"})
    nav = as(guided).language_nav

    expect(helper.recommended_paths).to(include(zhuyin_training_path))
    expect(helper.recommended_group?(group(nav, "sounds"))).to(be(true))
  end
end
