# frozen_string_literal: true

module StrokeGuideHelper
  FAINT = "fill-[color-mix(in_oklch,var(--foreground)_25%,var(--background))]"

  def stroke_example(stroke)
    outlines = stroke.outlines
    return if outlines.empty?

    label = t("stroke_guide.example", character: stroke.example, number: stroke.position)
    copybook_glyph(css: FAINT, label:) do
      safe_join(
        outlines.each.with_index(1).map { |path, number|
          tag.path(d: path, class: ("fill-brand" if number == stroke.position))
        }
      )
    end
  end
end
