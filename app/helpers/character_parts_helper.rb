# frozen_string_literal: true

module CharacterPartsHelper
  PROSE = %i[cue meaning note why hint].freeze

  def character_parts_items(value)
    case value
    when Array
      value.map { |item| character_parts_items(item) }
    when Hash
      value.to_h { |key, item| [key, PROSE.include?(key) ? mark_script(item) : character_parts_items(item)] }
    else
      value
    end
  end

  def character_parts_strokes(items) = items.to_h { |item| [item[:text], strokes_url_for(item[:text])] }

  def parts_tab_classes(active)
    class_names(
      "hit-area inline-flex min-h-9 mouse:min-h-8 shrink-0 whitespace-nowrap items-center gap-1.5 rounded-full border px-3 text-sm font-medium transition-colors",
      active ? "border-primary bg-primary/10 text-primary" : "border-border hover:bg-muted"
    )
  end
end
