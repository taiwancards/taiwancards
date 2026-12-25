# frozen_string_literal: true

require "rails_helper"

RSpec.describe NavHelper do
  def as(user)
    helper.define_singleton_method(:current_user) { user }
    helper
  end

  def group(nav, id) = nav.find { |entry| entry[:id] == id }

  def item_paths(nav, id) = group(nav, id)[:items].map(&:path)

  def tab_paths(nav, id, path) = group(nav, id)[:items].find { |item| item.path == path }.tabs.map(&:path)

  def every_path(nav) = nav.flat_map { |entry| entry[:items].flat_map(&:paths) }

  let(:learner) { build(:user, prefs: {"goal" => nil}) }

  before { use_calligraphy({}) }

  it "lays the menu out in seven groups for a learner and six for a guest" do
    expect(as(learner).language_nav.map { |entry| entry[:id] }).to(
      eq(%w[learn dictionary sounds characters tocfl taiwan settings])
    )
    expect(as(nil).language_nav.map { |entry| entry[:id] }).to(eq(%w[learn dictionary sounds characters tocfl taiwan]))
  end

  it "orders the study group by goal and keeps the exam tools out of it" do
    {
      nil => [course_path, desk_path, desks_path, reader_path, graded_path, placement_path, triage_path],
      "tocfl" => [desk_path, placement_path, course_path, desks_path, graded_path, reader_path, triage_path],
      "classes" => [desk_path, desks_path, triage_path, reader_path, graded_path, course_path, placement_path],
      "guided" => [desk_path, course_path, graded_path, reader_path, desks_path, placement_path, triage_path]
    }.each do |goal, paths|
      nav = as(build(:user, prefs: {"goal" => goal})).language_nav

      expect(item_paths(nav, "learn")).to(eq(paths), goal.inspect)
    end

    expect(item_paths(as(nil).language_nav, "learn")).to(eq([course_path, placement_path, graded_path]))
  end

  it "appends the owner-only pages to the study group" do
    nav = as(build(:user, restricted_content: true)).language_nav

    expect(item_paths(nav, "learn").last(3)).to(eq([textbook_path, textbook_phrases_path, stories_path]))
  end

  it "gathers grammar, confusable words and names into the dictionary" do
    expected = [
      dict_path,
      characters_path,
      sentences_path,
      grammar_path,
      radicals_path,
      liangci_path,
      zhuci_path,
      chengyu_path,
      word_pairs_path,
      names_path
    ]

    expect(item_paths(as(learner).language_nav, "dictionary")).to(eq(expected))
    expect(item_paths(as(nil).language_nav, "dictionary")).to(eq(expected))
  end

  it "puts theory and trainers of one topic under one item in the sounds group" do
    [learner, nil].each do |user|
      nav = as(user).language_nav

      expect(item_paths(nav, "sounds")).to(
        eq(
          [
            practice_zhuyin_path,
            tones_path,
            practice_listening_path,
            pronunciation_path,
            practice_dictation_path,
            practice_numbers_path
          ]
        )
      )
      expect(tab_paths(nav, "sounds", practice_zhuyin_path)).to(
        eq([practice_zhuyin_path, zhuyin_training_path, practice_drill_path, syllables_path])
      )
      expect(tab_paths(nav, "sounds", tones_path)).to(eq([tones_path, tones_drill_path]))
    end
  end

  it "groups writing, typing and Cangjie, with the locale-bound pages as before" do
    nav = as(learner).language_nav

    expect(item_paths(nav, "characters")).to(
      eq([writing_path, practice_characters_path, practice_typing_path, cangjie_lessons_path, variants_path])
    )
    expect(tab_paths(nav, "characters", writing_path)).to(
      eq([writing_path, copybook_path, copybook_sheet_path, hanzi_path])
    )
    expect(tab_paths(nav, "characters", cangjie_lessons_path)).to(eq([cangjie_lessons_path, cangjie_path]))

    I18n.with_locale(:ja) { expect(item_paths(as(learner).language_nav, "characters")).to(include(kanji_path)) }
    I18n.with_locale(:vi) { expect(item_paths(as(learner).language_nav, "characters")).to(include(variants_path)) }
    expect(item_paths(as(nil).language_nav, "characters")).to(eq(item_paths(nav, "characters")))
  end

  it "offers calligraphy after writing once there is something to read, with a tab for each page that has it" do
    use_calligraphy(calligraphy_fixture.except("works"))
    nav = as(nil).language_nav

    expect(item_paths(nav, "characters").first(2)).to(eq([writing_path, calligraphy_path]))
    expect(tab_paths(nav, "characters", calligraphy_path)).to(include(calligraphy_path, calligraphy_brush_path))
    expect(tab_paths(nav, "characters", calligraphy_path)).not_to(include(calligraphy_works_path))
    tab_paths(nav, "characters", calligraphy_path).each do |path|
      expect(helper.nav_item_lede(path)).to(be_present, path)
    end
  end

  it "collects everything about the TOCFL in one group, the plan only for a learner" do
    expect(item_paths(as(learner).language_nav, "tocfl")).to(
      eq([study_plan_path, exams_path, tocfl_levels_path, tbcl_levels_path, tocfl_exam_path])
    )
    expect(item_paths(as(nil).language_nav, "tocfl")).to(
      eq([exams_path, tocfl_levels_path, tbcl_levels_path, tocfl_exam_path])
    )
  end

  it "never lists a page twice" do
    users = [
      nil,
      learner,
      build(:user, restricted_content: true),
      *User::GOALS.map { |goal| build(:user, prefs: {"goal" => goal}) }
    ]

    %i[en ru ja vi].each do |locale|
      I18n.with_locale(locale) do
        users.each do |user|
          paths = every_path(as(user).language_nav)

          expect(paths.tally.select { |_path, count| count > 1 }.keys).to(be_empty, "#{locale} #{user&.goal.inspect}")
        end
      end
    end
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

  it "names a pinned tab page by its full title" do
    catalog = as(learner).mobile_tab_catalog

    expect(catalog.fetch(zhuyin_training_path).last).to(eq(I18n.t("nav.zhuyin_trainer")))
    expect(catalog.fetch(tones_drill_path).last).to(eq(I18n.t("nav.tones_drill")))
    expect(catalog.fetch(cangjie_path).last).to(eq(I18n.t("nav.cangjie")))
    expect(catalog.fetch(practice_zhuyin_path).last).to(eq(I18n.t("nav.zhuyin")))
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

  it "marks a group recommended through a page that is only a tab" do
    guided = create(:user, prefs: {"goal" => "guided", "level" => "0"})
    nav = as(guided).language_nav

    expect(helper.recommended_paths).to(include(zhuyin_training_path))
    expect(helper.recommended_group?(group(nav, "sounds"))).to(be(true))
  end
end
