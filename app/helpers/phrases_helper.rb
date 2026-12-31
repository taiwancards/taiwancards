# frozen_string_literal: true

module PhrasesHelper
  CHIP = "inline-flex shrink-0 min-h-11 items-center justify-center mouse:min-h-7 rounded-full border px-3 text-xs font-medium transition-colors"
  CHIP_ON = "border-primary bg-primary text-primary-foreground"
  CHIP_OFF = "border-border hover:bg-muted"

  def phrase_chip_class(active) = "#{CHIP} #{active ? CHIP_ON : CHIP_OFF}"

  def phrase_pattern_line(pattern)
    mandarin_line(
      pattern.parts.flat_map { |literal, name|
        next [literal] if name.nil?

        label = phrase_slot_label(name)
        [
          literal,
          mandarin_word(label, tag.span(label, class: "rounded px-1 text-primary bg-primary/10", lang: I18n.locale))
        ]
      }
    )
  end

  def phrase_slot_label(name)
    slot = Huayu::TaiwanPhrases.slot(name)
    slot ? slot.name(I18n.locale) : name
  end
end
