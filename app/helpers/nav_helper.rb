# frozen_string_literal: true

module NavHelper
  Item = Data.define(:icon, :label, :short, :path, :tabs, :inner) do
    def paths = tabs.empty? ? [path] : tabs.map(&:path)

    def pages = tabs.empty? ? [[path, icon, label]] : tabs.map { |tab| [tab.path, icon, tab.title] }
  end

  Tab = Data.define(:label, :title, :path)

  LESSON_RETURN = {
    "course#show" => "here",
    "starter_lessons#show" => "here",
    "course#index" => "forget",
    "desks#show" => "forget",
    "landing#show" => "forget"
  }.freeze

  def lesson_return_mode = LESSON_RETURN["#{controller_path}##{action_name}"]

  Section = Data.define(:label, :items)

  GROUPS = [
    {id: "study", key: :study, sections: :study_sections, guest_label: "study_guest"},
    {id: "sounds", key: :speaker, sections: :sounds_sections},
    {id: "dictionary", key: :characters, sections: :dictionary_sections},
    {id: "grammar", key: :book, sections: :grammar_sections},
    {id: "practice", key: :microphone, sections: :practice_sections},
    {id: "writing", key: :pencil, sections: :writing_sections},
    {id: "exams", key: :stats, sections: :exam_sections},
    {id: "taiwan", key: :map, sections: :taiwan_sections},
    {id: "profile", key: :user, sections: :profile_sections, signed_in: true}
  ].freeze

  def language_nav
    GROUPS.filter_map { |group| menu_entry(group) unless group[:signed_in] && current_user.nil? }
  end

  def menu_entry(group)
    label = (group[:guest_label] if current_user.nil?) || group[:id]
    sections = send(group[:sections])

    {
      type: :menu,
      id: group[:id],
      key: group[:key],
      label: t("nav.menu.groups.#{label}"),
      sections:,
      items: sections.flat_map(&:items)
    }
  end

  def menu_section(heading, *items)
    Section.new(label: heading && t("nav.menu.headings.#{heading}"), items: items.compact)
  end

  def menu_item(icon, name, path, **)
    label = t("nav.menu.items.#{name}")
    nav_item(icon, label, path, short: t("nav.menu.short.#{name}", default: label), **)
  end

  def nav_item(icon, label, path, short: label, tabs: [], inner: [])
    Item.new(
      icon:,
      label:,
      short:,
      path:,
      tabs: tabs.map { |tab_label, tab_path, title| Tab.new(label: tab_label, title: title || label, path: tab_path) },
      inner:
    )
  end

  def study_sections
    return [menu_section(nil, course_item, placement_item)] if current_user.nil?

    [
      menu_section(
        nil,
        menu_item(:decks, :decks, desks_path),
        course_item,
        placement_item,
        menu_item(:study, :triage, triage_path)
      ),
      (textbook_section if current_user.restricted_access?)
    ].compact
  end

  def course_item = menu_item(:study, :course, course_path)

  def placement_item = menu_item(:stats, :placement, placement_path)

  def today_item = (menu_item(:desk, :today, desk_path) if current_user)

  def textbook_section
    Section.new(
      label: t("nav.textbook"),
      items: [
        nav_item(:book, t("nav.textbook"), textbook_path),
        nav_item(:sentences, t("nav.phrase_drills"), textbook_phrases_path),
        nav_item(:book, t("nav.stories"), stories_path)
      ]
    )
  end

  def sounds_sections
    [
      menu_section(
        :zhuyin,
        menu_item(:book, :zhuyin, practice_zhuyin_path),
        menu_item(:words, :syllables, syllables_path),
        menu_item(:book, :graded_zhuyin, graded_series_path(level: "zhuyin")),
        menu_item(:speaker, :zhuyin_trainer, zhuyin_training_path),
        menu_item(:study, :sounds_drill, practice_drill_path),
        menu_item(:keyboard, :typing, practice_typing_path)
      ),
      menu_section(
        :tones,
        menu_item(:book, :tones, tones_path),
        menu_item(:speaker, :tones_drill, tones_drill_path)
      )
    ]
  end

  def dictionary_sections
    [
      menu_section(
        nil,
        menu_item(:characters, :radicals, radicals_path),
        menu_item(:characters, :characters, characters_path),
        character_sheets_item,
        menu_item(:pencil, :handwriting, handwriting_path),
        menu_item(:translate, :dict, dict_path),
        menu_item(:sentences, :sentences, sentences_path)
      ),
      menu_section(
        :collections,
        menu_item(:words, :everyday, everyday_path),
        menu_item(:health, :medicine, medicine_path),
        menu_item(:book, :chengyu, chengyu_path),
        menu_item(:translate, :variants, variants_path),
        (menu_item(:characters, :kanji, kanji_path) if Locales.kanji_bridge?)
      )
    ]
  end

  def grammar_sections
    [
      menu_section(
        nil,
        menu_item(:book, :grammar, grammar_path),
        menu_item(:words, :liangci, liangci_path),
        menu_item(:words, :zhuci, zhuci_path),
        menu_item(:words, :word_pairs, word_pairs_path),
        menu_item(:stats, :numbers, practice_numbers_path)
      )
    ]
  end

  def practice_sections
    [
      menu_section(
        nil,
        menu_item(:book, :graded, graded_path),
        (menu_item(:translate, :reader, reader_path) if current_user),
        (menu_item(:camera, :scan, new_scan_path) if current_user),
        menu_item(:speaker, :listening, practice_listening_path),
        menu_item(:pencil, :dictation, practice_dictation_path),
        menu_item(:microphone, :pronunciation, pronunciation_path),
        menu_item(:sentences, :phrases, phrases_path)
      )
    ]
  end

  def writing_sections
    [
      menu_section(
        :by_hand,
        menu_item(:printer, :copybook_sheet, copybook_sheet_path),
        menu_item(:pencil, :writing, writing_path),
        calligraphy_item
      ),
      menu_section(
        :structure,
        menu_item(:characters, :hanzi, hanzi_path),
        menu_item(:pencil, :copybook, copybook_path),
        menu_item(:study, :character_parts, practice_characters_path)
      ),
      menu_section(
        :cangjie,
        menu_item(:keyboard, :cangjie_lessons, cangjie_lessons_path),
        menu_item(:keyboard, :cangjie, cangjie_path)
      )
    ]
  end

  def exam_sections
    [
      menu_section(
        nil,
        menu_item(:stats, :exams, exams_path),
        (menu_item(:stats, :plan, study_plan_path) if current_user),
        menu_item(:book, :tocfl_exam, tocfl_exam_path),
        menu_item(:words, :tocfl, tocfl_levels_path),
        menu_item(:words, :tbcl, tbcl_levels_path),
        menu_item(:book, :naturalization, naturalization_path)
      )
    ]
  end

  def taiwan_sections
    [
      menu_section(
        nil,
        menu_item(:user, :names, names_path),
        menu_item(:map, :map, map_path),
        menu_item(:map, :metro, metro_path),
        menu_item(:book, :culture, culture_path),
        menu_item(:book, :graded_taiwan, graded_series_path(level: "taiwan")),
        menu_item(:desk, :calendar, calendar_path),
        menu_item(:desk, :festivals, festivals_path),
        menu_item(:study, :games, games_path)
      ),
      menu_section(
        :papers,
        menu_item(:book, :notices, notices_path),
        menu_item(:book, :laws, laws_path)
      ),
      menu_section(:other_languages, wenyan_item, (old_chinese_item if Locales.old_chinese?))
    ].compact
  end

  def wenyan_item
    lessons = Huayu::WenyanLessons.lessons
    menu_item(:book, :wenyan, wenyan_path, inner: lessons.map { |lesson| wenyan_lesson_path(id: lesson.slug) })
  end

  def old_chinese_item
    lessons = Huayu::OldChineseLessons.lessons
    inner = lessons.map { |lesson| old_chinese_lesson_path(id: lesson.slug) }
    menu_item(:book, :old_chinese, old_chinese_path, inner:)
  end

  def profile_sections
    [
      menu_section(
        nil,
        menu_item(:stats, :progress, progress_path),
        menu_item(:pencil, :mistakes, mistakes_path)
      ),
      menu_section(
        :settings,
        menu_item(:user, :profile, profile_path),
        menu_item(:settings, :settings, edit_settings_path)
      )
    ]
  end

  def character_sheets_item
    first, *rest = Huayu::CharacterSheet.levels
    return if first.nil?

    menu_item(
      :printer,
      :character_sheets,
      tbcl_characters_path(id: first),
      inner: rest.map { |level| tbcl_characters_path(id: level) }
    )
  end

  def calligraphy_item
    pages = Huayu::Calligraphy.listed
    return if pages.empty?

    menu_item(
      :pencil,
      :calligraphy,
      calligraphy_path,
      tabs: pages.map { |page| [calligraphy_tab(page), calligraphy_page_path(page), calligraphy_title(page)] },
      inner: Huayu::Calligraphy.listed_scripts.map { |script| calligraphy_page_path(script) }
    )
  end

  def page_strips
    [
      nav_item(
        :book,
        t("nav.zhuyin"),
        practice_zhuyin_path,
        tabs: [
          [t("nav.section_tab.theory"), practice_zhuyin_path],
          [t("nav.section_tab.by_ear"), zhuyin_training_path],
          [t("nav.sounds_drill"), practice_drill_path],
          [t("nav.syllables"), syllables_path]
        ]
      ),
      nav_item(
        :study,
        t("nav.tones"),
        tones_path,
        tabs: [
          [t("nav.section_tab.theory"), tones_path],
          [t("nav.section_tab.by_ear"), tones_drill_path]
        ]
      ),
      nav_item(
        :pencil,
        t("nav.writing"),
        writing_path,
        tabs: [
          [t("nav.section_tab.practice"), writing_path],
          [t("nav.copybook"), copybook_path],
          [t("copybook.title"), copybook_sheet_path],
          [t("nav.hanzi"), hanzi_path]
        ]
      ),
      calligraphy_item,
      nav_item(
        :keyboard,
        t("nav.cangjie_book"),
        cangjie_lessons_path,
        tabs: [
          [t("nav.section_tab.lessons"), cangjie_lessons_path],
          [t("nav.section_tab.trainer"), cangjie_path]
        ]
      )
    ].compact
  end

  def recommended_paths
    return @recommended_paths if defined?(@recommended_paths)

    @recommended_paths = case current_user&.goal
    when "tocfl"
      [study_plan_path, exams_path, grammar_path]
    when "classes"
      [desks_path, triage_path, dict_path]
    when "guided"
      if current_user.level_grade.zero?
        [zhuyin_training_path, course_path, pronunciation_path]
      else
        [
          course_path,
          graded_path,
          pronunciation_path
        ]
      end
    else
      []
    end
      .to_set
  end

  def recommended?(path) = recommended_paths.include?(path)

  def nav_item_recommended?(item) = item.paths.any? { |path| recommended?(path) }

  def recommended_group?(entry) = entry[:items].any? { |item| nav_item_recommended?(item) }

  MOBILE_TAB_SLOTS = 4

  def mobile_tab_groups
    seen = Set.new
    mobile_tab_entries.map { |label, items| [label, items.flat_map(&:pages).select { |path, *| seen.add?(path) }] }
  end

  def mobile_tab_catalog
    mobile_tab_entries.flat_map { |_label, items| items.flat_map(&:pages) }.to_h { |path, icon_key, label|
      [path, [icon_key, label]]
    }
  end

  def mobile_tab_entries
    language_nav.each_with_index.map { |entry, index|
      [entry[:label], index.zero? ? [today_item, *entry[:items]].compact : entry[:items]]
    }
  end

  def default_mobile_tabs
    return [characters_path, dict_path, grammar_path, everyday_path] if current_user.nil?

    case current_user.goal
    when "tocfl"
      [desk_path, exams_path, grammar_path, dict_path]
    when "classes"
      [desk_path, desks_path, dict_path, reader_path]
    when "guided"
      [desk_path, course_path, graded_path, pronunciation_path]
    else
      [desk_path, desks_path, reader_path, pronunciation_path]
    end
  end

  def mobile_tabs
    catalog = mobile_tab_catalog
    chosen = current_user&.mobile_tabs.to_a.select { |path| catalog.key?(path) }
    chosen = default_mobile_tabs.select { |path| catalog.key?(path) } if chosen.empty?

    chosen.first(MOBILE_TAB_SLOTS).map { |path| [*catalog.fetch(path), path] }
  end

  def nav_item_key(path)
    slug = Locales.strip(path.to_s).split("?").first.to_s.gsub(%r{\A/+|/+\z}, "").tr("/", "-")
    slug.presence || "home"
  end

  def nav_item_lede(path) = t("nav.item_lede.#{nav_item_key(path)}", default: nil)

  def nav_tab_label(path, fallback) = t("nav.tab.#{nav_item_key(path)}", default: fallback)

  def nav_item_filter_text(item)
    words = [item.label, nav_item_lede(item.path)]
    item.tabs.each { |tab| words.push(tab.label, tab.title, nav_item_lede(tab.path)) }
    words.compact.uniq.join(" ").downcase
  end

  def nav_item_active?(item) = [*item.paths, *item.inner].any? { |path| current_page?(path) }

  def active_nav_entry(nav) = nav.find { |entry| entry[:items].any? { |item| nav_item_active?(item) } }

  def nav_section_item = page_strips.find { |item| nav_item_active?(item) }

  def nav_panel_position(index, count) = class_names("max-xl:left-4", index * 2 < count ? "xl:left-0" : "xl:right-0")

  def nav_top_classes(active)
    class_names(
      "flex items-center gap-1 whitespace-nowrap border-b-2 px-1 py-2.5 text-sm font-medium transition-colors lg:px-2 xl:gap-1.5 xl:px-3",
      active ? "border-primary text-foreground" : "border-transparent text-muted-foreground hover:text-foreground"
    )
  end

  def nav_menu_item_classes(active)
    class_names(
      "flex items-center gap-2 rounded-md px-2 py-1.5 text-sm font-medium transition-colors",
      active ? "bg-muted text-foreground" : "hover:bg-muted"
    )
  end
end
