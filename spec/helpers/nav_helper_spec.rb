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

  it "opens the day with one press and lays the rest out in seven groups" do
    groups = %w[study dictionary speech reading writing exams taiwan]

    expect(as(learner).language_nav.map { |entry| entry[:id] }).to(eq(["today", *groups]))
    expect(as(learner).language_nav.first).to(include(type: :link, path: desk_path))
    expect(as(nil).language_nav.map { |entry| entry[:id] }).to(eq(groups))
  end

  it "puts the decks first for a class-goer and the course first for everyone else" do
    {nil => course_path, "tocfl" => course_path, "guided" => course_path, "classes" => desks_path}.each do |goal, path|
      nav = as(build(:user, prefs: {"goal" => goal})).language_nav

      expect(item_paths(nav, "study").first).to(eq(path), goal.inspect)
      expect(item_paths(nav, "study")).to(
        include(course_path, desks_path, triage_path, progress_path, placement_path, study_plan_path)
      )
    end
  end

  it "offers a guest only what works without an account" do
    nav = as(nil).language_nav

    expect(item_paths(nav, "study")).to(eq([course_path, placement_path]))
    expect(item_paths(nav, "reading")).to(eq([graded_path]))
    expect(every_path(nav)).not_to(include(study_plan_path, new_scan_path, profile_path))
  end

  it "adds the owner-only pages to the study group" do
    expect(item_paths(as(learner).language_nav, "study")).not_to(include(textbook_path))
    nav = as(build(:user, restricted_content: true)).language_nav

    expect(item_paths(nav, "study")).to(include(textbook_path, textbook_phrases_path, stories_path))
  end

  it "gives every page its own line instead of hiding it behind another one" do
    nav = as(learner).language_nav

    expect(item_paths(nav, "speech")).to(
      include(practice_zhuyin_path, zhuyin_training_path, practice_drill_path, syllables_path, tones_drill_path)
    )
    expect(item_paths(nav, "writing")).to(
      include(copybook_sheet_path, copybook_path, writing_path, hanzi_path, cangjie_lessons_path, cangjie_path)
    )
    expect(item_paths(nav, "writing").first).to(eq(copybook_sheet_path))
    expect(item_paths(nav, "reading")).to(eq([graded_path, reader_path, new_scan_path]))
  end

  it "names every line of a group differently in every language" do
    Locales::ALL.each do |locale|
      I18n.with_locale(locale) do
        as(learner).language_nav.each do |entry|
          labels = entry[:items].map(&:label)

          expect(labels.uniq).to(eq(labels), "#{locale} #{entry[:id]}")
          expect(labels.join).not_to(include("ranslation missing"), "#{locale} #{entry[:id]}")
        end
      end
    end
  end

  it "shows the comparison with kanji only in the Japanese edition" do
    expect(every_path(as(learner).language_nav)).not_to(include(kanji_path))
    I18n.with_locale(:ja) { expect(item_paths(as(learner).language_nav, "dictionary")).to(include(kanji_path)) }
  end

  it "offers calligraphy once there is something to read, with a tab for each page that has it" do
    expect(every_path(as(nil).language_nav)).not_to(include(calligraphy_path))
    use_calligraphy(calligraphy_fixture.except("works"))
    item = group(as(nil).language_nav, "writing")[:items].find { |entry| entry.path == calligraphy_path }

    expect(item.tabs.map(&:path)).to(include(calligraphy_path, calligraphy_brush_path))
    expect(item.tabs.map(&:path)).not_to(include(calligraphy_works_path))
    item.tabs.each { |tab| expect(helper.nav_item_lede(tab.path)).to(be_present, tab.path) }
  end

  it "lists twice only the pages people look for in two places" do
    paths = every_path(as(build(:user, restricted_content: true)).language_nav)

    expect(paths.tally.select { |_path, count| count > 1 }.keys).to(
      contain_exactly(placement_path, study_plan_path, naturalization_path)
    )
    pinned = helper.mobile_tab_groups.flat_map { |_label, entries| entries.map(&:first) }
    expect(pinned.uniq).to(eq(pinned))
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
    expect(helper.recommended_group?(group(nav, "speech"))).to(be(true))
  end
end
