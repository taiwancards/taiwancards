# frozen_string_literal: true

module CopybookHelper
  PAGE_COLUMNS = 6
  TRACED = 3
  EMPTY = 7
  STEP_SIZES = {0..12 => nil, 13..20 => "copy-steps-many", 21.. => "copy-steps-most"}.freeze

  def copybook_pages(entries)
    entries.each_slice(PAGE_COLUMNS).map { |page| page + Array.new(PAGE_COLUMNS - page.size) }
  end

  def copybook_steps_class(entry)
    size = STEP_SIZES.find { |range, _| range.cover?(entry.strokes.size) }&.last if entry
    class_names("copy-steps", size)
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
end
