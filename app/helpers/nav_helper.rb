# frozen_string_literal: true

module NavHelper
  Item = Data.define(:icon, :label, :path, :tabs, :inner) do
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

  def language_nav
    taiwan_nav
  end

  GROUPS = [
    {id: "learn", key: :study, items: :learn_items, guest_label: "group_learn_guest"},
    {id: "dictionary", key: :characters, items: :dictionary_items},
    {id: "sounds", key: :speaker, items: :sounds_items},
    {id: "characters", key: :pencil, items: :characters_items},
    {id: "tocfl", key: :stats, items: :tocfl_items},
    {id: "taiwan", key: :desk, items: :taiwan_items},
    {id: "settings", key: :settings, items: :settings_items, signed_in: true}
  ].freeze

  def taiwan_nav
    GROUPS.filter_map do |group|
      next if group[:signed_in] && current_user.nil?

      {
        type: :menu,
        id: group[:id],
        key: group[:key],
        label: t("nav.#{(group[:guest_label] if current_user.nil?) || "group_#{group[:id]}"}"),
        items: send(group[:items])
      }
    end
  end

  def nav_item(icon, label, path, tabs: [], inner: [])
    Item.new(
      icon:,
      label:,
      path:,
      tabs: tabs.map { |tab_label, tab_path, title| Tab.new(label: tab_label, title: title || label, path: tab_path) },
      inner:
    )
  end

  LEARN_ORDER = {
    nil => %i[course today decks reader graded placement triage],
    "tocfl" => %i[today placement course decks graded reader triage],
    "classes" => %i[today decks triage reader graded course placement],
    "guided" => %i[today course graded reader decks placement triage]
  }.freeze

  def learn_catalog
    {
      course: nav_item(:study, t("nav.course"), course_path),
      today: nav_item(:desk, t("nav.today"), desk_path),
      decks: nav_item(:decks, t("nav.my_desks"), desks_path),
      reader: nav_item(:book, t("nav.reader"), reader_path),
      graded: nav_item(:book, t("nav.graded"), graded_path),
      placement: nav_item(:stats, t("nav.placement"), placement_path),
      triage: nav_item(:study, t("nav.triage"), triage_path)
    }
  end

  GUEST_LEARN = %i[course placement graded].freeze

  def learn_items
    catalog = learn_catalog
    return GUEST_LEARN.map { |key| catalog.fetch(key) } if current_user.nil?

    items = LEARN_ORDER.fetch(current_user.goal, LEARN_ORDER[nil]).map { |key| catalog.fetch(key) }
    if current_user.restricted_access?
      items << nav_item(:book, t("nav.textbook"), textbook_path)
      items << nav_item(:sentences, t("nav.phrase_drills"), textbook_phrases_path)
      items << nav_item(:book, t("nav.stories"), stories_path)
    end

    items
  end

  def dictionary_items
    [
      nav_item(:translate, t("nav.dict"), dict_path),
      nav_item(:characters, t("nav.characters"), characters_path),
      nav_item(:sentences, t("nav.sentences"), sentences_path),
      nav_item(:book, t("nav.grammar"), grammar_path),
      nav_item(:pencil, t("nav.radicals"), radicals_path),
      nav_item(:words, t("nav.liangci"), liangci_path),
      nav_item(:speaker, t("nav.zhuci"), zhuci_path),
      nav_item(:book, t("nav.chengyu"), chengyu_path),
      nav_item(:book, t("nav.word_pairs"), word_pairs_path),
      nav_item(:book, t("nav.names"), names_path)
    ]
  end

  def sounds_items
    [
      nav_item(
        :book,
        t("nav.zhuyin"),
        practice_zhuyin_path,
        tabs: [
          [t("nav.section_tab.theory"), practice_zhuyin_path],
          [t("nav.section_tab.by_ear"), zhuyin_training_path, t("nav.zhuyin_trainer")],
          [t("nav.sounds_drill"), practice_drill_path, t("nav.sounds_drill")],
          [t("nav.syllables"), syllables_path, t("nav.syllables")]
        ]
      ),
      nav_item(
        :study,
        t("nav.tones"),
        tones_path,
        tabs: [
          [t("nav.section_tab.theory"), tones_path],
          [t("nav.section_tab.by_ear"), tones_drill_path, t("nav.tones_drill")]
        ]
      ),
      nav_item(:speaker, t("nav.listening_drill"), practice_listening_path),
      nav_item(:stats, t("nav.pronunciation"), pronunciation_path),
      nav_item(:speaker, t("nav.dictation"), practice_dictation_path),
      nav_item(:stats, t("nav.numbers"), practice_numbers_path)
    ]
  end

  def characters_items
    [
      nav_item(
        :pencil,
        t("nav.writing"),
        writing_path,
        tabs: [
          [t("nav.section_tab.practice"), writing_path],
          [t("nav.copybook"), copybook_path, t("stroke_guide.title")],
          [t("copybook.title"), copybook_sheet_path, t("copybook.title")],
          [t("nav.hanzi"), hanzi_path, t("nav.hanzi")]
        ]
      ),
      calligraphy_item,
      nav_item(:characters, t("nav.character_parts"), practice_characters_path),
      nav_item(:keyboard, t("nav.typing"), practice_typing_path),
      nav_item(
        :keyboard,
        t("nav.cangjie_book"),
        cangjie_lessons_path,
        tabs: [
          [t("nav.section_tab.lessons"), cangjie_lessons_path],
          [t("nav.section_tab.trainer"), cangjie_path, t("nav.cangjie")]
        ]
      ),
      nav_item(:characters, t("nav.variants"), variants_path),
      (nav_item(:characters, t("kanji_bridge.nav"), kanji_path) if Locales.kanji_bridge?)
    ].compact
  end

  def calligraphy_item
    pages = Huayu::Calligraphy.listed
    return if pages.empty?

    nav_item(
      :pencil,
      t("nav.calligraphy"),
      calligraphy_path,
      tabs: pages.map { |page| [calligraphy_tab(page), calligraphy_page_path(page), calligraphy_title(page)] },
      inner: Huayu::Calligraphy.listed_scripts.map { |script| calligraphy_page_path(script) }
    )
  end

  def tocfl_items
    [
      (nav_item(:stats, t("nav.plan"), study_plan_path) if current_user),
      nav_item(:stats, t("nav.exams"), exams_path),
      nav_item(:stats, t("nav.tocfl"), tocfl_levels_path),
      nav_item(:stats, t("nav.tbcl"), tbcl_levels_path),
      nav_item(:book, t("tocfl.guide_link"), tocfl_exam_path)
    ].compact
  end

  def taiwan_items
    [
      nav_item(:sentences, t("nav.everyday"), everyday_path),
      nav_item(:book, t("nav.phrases"), phrases_path),
      nav_item(:book, t("nav.notices"), notices_path),
      nav_item(:book, t("nav.laws"), laws_path),
      nav_item(:book, t("nav.naturalization"), naturalization_path),
      nav_item(:map, t("nav.map"), map_path),
      nav_item(:desk, t("nav.metro"), metro_path),
      nav_item(:book, t("nav.calendar"), calendar_path),
      nav_item(:book, t("nav.festivals"), festivals_path),
      nav_item(:health, t("nav.medicine"), medicine_path),
      nav_item(:book, t("nav.culture"), culture_path),
      nav_item(:desk, t("nav.games"), games_path)
    ]
  end

  def settings_items
    [
      nav_item(:user, t("nav.profile"), profile_path),
      nav_item(:stats, t("nav.progress"), progress_path),
      nav_item(:settings, t("nav.settings"), edit_settings_path)
    ]
  end

  def recommended_paths
    return @recommended_paths if defined?(@recommended_paths)

    @recommended_paths = case current_user&.goal
    when "tocfl"
      [study_plan_path, exams_path, grammar_path]
    when "classes"
      [desks_path, triage_path, dict_path]
    when "guided"
      current_user.level_grade.zero? ? [zhuyin_training_path, course_path, pronunciation_path] : [
        course_path,
        graded_path,
        pronunciation_path
      ]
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
    language_nav.map { |entry| [entry[:label], entry[:items].flat_map(&:pages)] }
  end

  def mobile_tab_catalog
    language_nav.flat_map { |entry| entry[:items].flat_map(&:pages) }.to_h { |path, icon_key, label|
      [path, [icon_key, label]]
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

  def nav_entry_active?(entry)
    if entry[:type] == :menu
      entry[:items].any? { |item| nav_item_active?(item) }
    else
      current_page?(entry[:path])
    end
  end

  def nav_section_item
    language_nav.flat_map { |entry| entry[:items] }.find { |item| item.tabs.any? && nav_item_active?(item) }
  end

  def nav_top_classes(active)
    class_names(
      "flex items-center gap-1 whitespace-nowrap border-b-2 px-2 py-2.5 text-sm font-medium transition-colors lg:gap-1.5 lg:px-3",
      active ? "border-primary text-foreground" : "border-transparent text-muted-foreground hover:text-foreground"
    )
  end

  def nav_menu_item_classes(active)
    class_names(
      "flex items-center gap-2 rounded-md px-3 py-2 text-sm font-medium transition-colors",
      active ? "bg-muted text-foreground" : "text-muted-foreground hover:bg-muted hover:text-foreground"
    )
  end
end
