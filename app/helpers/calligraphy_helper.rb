# frozen_string_literal: true

module CalligraphyHelper
  OUTBOUND = "inline-flex min-h-11 items-center text-sm text-brand hover:underline mouse:min-h-0"
  CHIP = "inline-flex min-h-11 items-center rounded-full border border-border px-3 text-sm transition-colors hover:bg-muted mouse:min-h-8"
  BUTTON = "inline-flex min-h-11 items-center rounded-lg border border-border px-3 text-sm font-medium transition-colors hover:bg-muted mouse:min-h-8"
  WHOLE_CENTIMETER = 10
  LIVING_IN_WORKS = %w[running cursive].freeze

  def calligraphy_page_path(page)
    return calligraphy_path if page == "start"
    return copybook_path if page == "copybook"
    return calligraphy_script_path(script: page) if Huayu::Calligraphy::SCRIPTS.include?(page)

    public_send(:"calligraphy_#{page}_path")
  end

  def calligraphy_title(page)
    return t("stroke_guide.title") if page == "copybook"

    t("calligraphy.pages.#{page}")
  end

  def calligraphy_tab(page) = t("nav.tab.#{page == "start" ? "calligraphy" : "calligraphy-#{page}"}")

  def calligraphy_tabs(current)
    current = "scripts" if Huayu::Calligraphy::SCRIPTS.include?(current)
    Huayu::Calligraphy.listed.map { |page| [calligraphy_tab(page), calligraphy_page_path(page), page == current] }
  end

  def calligraphy_linkable?(page)
    page == "copybook" || Huayu::Calligraphy.listed.include?(page) || Huayu::Calligraphy.listed_scripts.include?(page)
  end

  def calligraphy_sheet_path(sheet) = copybook_sheet_path(Rack::Utils.parse_query(sheet).symbolize_keys)

  def calligraphy_sheet_link(label, path, style: BUTTON)
    return link_to(label, path, class: style) if authenticated?

    hint = tag.span(t("calligraphy.after_sign_in"), class: "font-normal text-muted-foreground")
    link_to(safe_join([label, hint], " "), path, class: "#{style} flex-wrap gap-x-1.5")
  end

  def calligraphy_term_note(group, text)
    note = group.japanese_notes[text] if I18n.locale == :ja
    note || calligraphy_glossary[text]&.gloss
  end

  def calligraphy_cell(tool)
    first, last = Array(tool.cell).minmax
    return if first.nil?

    t("calligraphy.cell", size: [first, last].uniq.join("–"))
  end

  def calligraphy_brush_cells = Huayu::CopybookLayout::CELLS.select { |cell| (cell % WHOLE_CENTIMETER).zero? }

  def calligraphy_overlay_scripts
    Huayu::CopybookLayout::SCRIPTS.filter_map do |script|
      font = whole_font(script)
      [script, font] if font || script == "regular"
    end
  end

  def calligraphy_overlay_label(script)
    {"regular" => "standard_form", "clerical" => "clerical_font", "seal" => "seal_general"}.fetch(script)
  end

  def calligraphy_glossary = @calligraphy_glossary ||= Huayu::Calligraphy.glossary

  def stroke_anchor(stroke) = "stroke-#{stroke.gsub(/\s+/, "-")}"

  def whole_font(script) = Huayu::Calligraphy.font(script)

  def script_viewer_path(character)
    return unless calligraphy_linkable?("scripts") && Huayu::StrokeData.has?(character)

    calligraphy_scripts_path(char: character, anchor: "viewer")
  end

  def script_viewer = @script_viewer ||= Huayu::ScriptViewer.new(params[:char])
end
