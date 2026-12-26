# frozen_string_literal: true

module CopybookHelper
  STEP_SIZES = {0..12 => nil, 13..20 => "copy-steps-many", 21.. => "copy-steps-most"}.freeze
  GRAYS = {"light" => "#dedede", "medium" => "#c4c4c4", "dark" => "#8c8c8c", "black" => "#000"}.freeze
  GUIDES = {
    "tian" => [[0.5, 0, 0.5, 1], [0, 0.5, 1, 0.5]],
    "mi" => [[0.5, 0, 0.5, 1], [0, 0.5, 1, 0.5], [0, 0, 1, 1], [1, 0, 0, 1]],
    "jiugong" => [[1 / 3r, 0, 1 / 3r, 1], [2 / 3r, 0, 2 / 3r, 1], [0, 1 / 3r, 1, 1 / 3r], [0, 2 / 3r, 1, 2 / 3r]],
    "none" => []
  }.freeze
  CELL_BASIS = {
    15 => "school",
    20 => "school",
    57 => "sheet24",
    60 => "large_brush",
    70 => "contest_school",
    73 => "sheet15",
    75 => "grid_paper",
    80 => "contest_adult"
  }.freeze

  def copybook_pages(entries, layout)
    entries.each_slice(layout.per_page).map { |page| page + Array.new(layout.per_page - page.size) }
  end

  def copybook_rows(page, layout)
    span = layout.cells_per_character
    packed = [layout.columns / span, 1].max
    width = [span, layout.columns].max.ceildiv(layout.columns) * layout.columns
    page
      .each_slice(packed)
      .flat_map { |entries|
        cells = entries.flat_map { |entry| copybook_character_cells(entry, layout) }
        cells + Array.new(width - cells.size) { [nil, :empty] }
      }
      .each_slice(layout.columns)
      .to_a
  end

  def copybook_character_cells(entry, layout)
    alone = layout.cells_per_character == 1
    [[entry, alone ? :alone : :model]] +
      Array.new(layout.traced) { [entry, :traced] } +
      Array.new(layout.empty) { [nil, :empty] }
  end

  def copybook_page_style(layout, cell: layout.cell)
    "--cell:#{cell};--trace:#{GRAYS.fetch(layout.gray)}"
  end

  def copybook_steps_class(entry)
    size = STEP_SIZES.find { |range, _| range.cover?(entry.strokes.size) }&.last if entry
    class_names("copy-steps", size)
  end

  def copybook_guide_symbol(layout, cell: layout.cell, outline: layout.large?)
    fine = cell >= Huayu::CopybookLayout::LARGE ? 0.25 : 0.15
    lines = GUIDES.fetch(layout.grid).map do |line|
      x1, y1, x2, y2 = line.map { |share| (share * cell).to_f.round(3) }
      tag.line(x1:, y1:, x2:, y2:, stroke: "#bbb", "stroke-width": fine, "stroke-dasharray": "#{fine * 4} #{fine * 3}")
    end

    if outline
      ink = layout.contest? ? "#000" : "#555"
      lines << tag.rect(width: cell, height: cell, fill: "none", stroke: ink, "stroke-width": 0.4)
    end

    tag.symbol(safe_join(lines), id: copybook_guide_id(cell), viewBox: "0 0 #{cell} #{cell}", overflow: "visible")
  end

  def copybook_guide_id(cell) = "copy-guide-#{cell}"

  def copybook_guide(cell)
    tag.svg(tag.use(href: "##{copybook_guide_id(cell)}"), class: "copy-guide", aria: {hidden: true})
  end

  def copybook_glyph(css: nil, label: nil, &)
    tag
      .svg(
        viewBox: "0 0 1024 1024",
        class: class_names("copy-glyph", css),
        role: ("img" if label),
        aria: label ? {label:} : {hidden: true}
      ) { tag.g(transform: "translate(0 900) scale(1 -1)", &) }
  end

  def copybook_character(entry, layout, css: nil, label: nil)
    return copybook_glyph(css:, label:) { copybook_strokes(entry) } if layout.regular?

    tag.span(entry.text, class: class_names("copy-font", css), lang: "zh-TW", aria: {hidden: (true unless label)})
  end

  def copybook_stroke_id(entry, index) = "copy-#{entry.text.ord.to_s(16)}-#{index}"

  def copybook_strokes(entry, upto: entry.strokes.size, last: nil)
    safe_join(
      Array.new(upto) { |index|
        tag.use(href: "##{copybook_stroke_id(entry, index)}", class: (last if index == upto - 1))
      }
    )
  end

  def copybook_zhuyin(zhuyin)
    syllable = zhuyin.to_s
    neutral = syllable.start_with?(ZhuyinHelper::NEUTRAL)
    letters = syllable.delete_prefix(ZhuyinHelper::NEUTRAL).chars
    tone = letters.pop if ZhuyinHelper::TONES.include?(letters.last)
    tag.span(class: "copy-sound zhuyin", lang: "zh-TW") do
      safe_join(
        [
          (tag.span(ZhuyinHelper::NEUTRAL, class: "copy-neutral") if neutral),
          *letters.map { |letter| tag.span(letter) },
          (tag.span(tone, class: "copy-tone") if tone)
        ].compact
      )
    end
  end

  def copybook_ruler(css: nil)
    length = Huayu::CopybookLayout::RULER
    ticks = (0..length).step(5).map do |at|
      tag.line(x1: at, x2: at, y1: 3, y2: (at % 10).zero? ? 0.6 : 1.8)
    end

    tag.svg(
      safe_join([tag.line(x1: 0, x2: length, y1: 3, y2: 3, class: "copy-hundred"), *ticks]),
      viewBox: "-0.5 0 #{length + 1} 3.5",
      class: class_names("copy-ruler", css),
      role: "img",
      aria: {label: "#{length} mm"}
    )
  end

  def copybook_font_face(font)
    "@font-face{font-family:'#{font.family}';font-display:block;src:url('#{font.url}')}" \
      ".copy-pages{--copy-font:'#{font.family}'}"
      .html_safe
  end

  def copybook_link(layout, **changes)
    from = params[:from].to_s.presence
    copybook_sheet_path(**{from:, text: @text.presence, **layout.chosen, **changes}.compact)
  end

  def copybook_fresh_link(**settings)
    copybook_sheet_path(**{from: params[:from].to_s.presence, text: @text.presence, **settings}.compact)
  end

  def copybook_cell_option(cell)
    basis = CELL_BASIS[cell]
    basis ? t("copybook.cells.#{basis}", size: cell) : "#{cell} mm"
  end

  def copybook_script_option(script)
    font = Huayu::Calligraphy.font(script)
    [calligraphy_title(script), font && file_size(font.megabytes)].compact.join(" · ")
  end
end
