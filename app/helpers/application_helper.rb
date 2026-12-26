# frozen_string_literal: true

module ApplicationHelper
  LAUNCH_YEAR = 2024

  PAGE_WIDTH = "max-w-7xl"

  def page_width_class = PAGE_WIDTH

  def launch_year_range
    current = Time.current.year
    current <= LAUNCH_YEAR ? LAUNCH_YEAR.to_s : "#{LAUNCH_YEAR}–#{current}"
  end

  def input_classes
    "w-full rounded-md border border-input bg-background px-3 py-2 text-sm shadow-xs outline-none focus:ring-2 focus:ring-ring"
  end

  def locale_options
    I18n.available_locales.map { |code| [t("locales.#{code}", locale: code), code.to_s] }
  end

  def remember_language(code)
    {
      controller: "language-memory",
      language_memory_code_value: code,
      action: "language-memory#remember"
    }
  end

  def file_size(megabytes)
    "#{number_with_precision(megabytes, precision: 1, strip_insignificant_zeros: true)} #{t("offline.megabyte")}"
  end

  def score_badge(lexeme)
    return if lexeme.score.nil?

    value = lexeme.score.round.clamp(1, 999)
    hue = (120 * (1 - (value / 999.0))).round
    tag.span(
      value,
      class: "inline-flex items-center rounded-full border-2 px-2 py-0.5 text-xs font-semibold tabular-nums",
      style: "border-color: hsl(#{hue} 75% 45%); color: hsl(#{hue} 80% 38%)",
      title: t("words.score_hint")
    )
  end
end
