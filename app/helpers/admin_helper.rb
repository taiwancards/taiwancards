# frozen_string_literal: true

module AdminHelper
  REGIONAL_INDICATOR_OFFSET = 0x1F1A5
  REVIEW_OUTCOME_CLASSES = {
    "failed" => "border-destructive/40 bg-destructive/10 text-destructive",
    "hard" => "border-amber-400/60 text-amber-700",
    "passed" => "border-border"
  }.freeze

  def review_card_path(card)
    return grammar_lesson_path(card[:lesson]) if card.grammar? && card[:lesson].present?

    card.character? ? character_path(card.text) : dict_entry_path(card.text)
  end

  REVIEW_CHIPS_VISIBLE = 40
  REVIEW_CHIP_CLASSES = "inline-flex min-h-8 items-baseline gap-0.5 rounded-md border px-1.5 py-0.5 text-base " \
    "leading-snug hover:bg-muted"

  def review_learner_label(user) = user&.display_name || t("admin.reviews.deleted")

  def review_outcome_label(outcome)
    @review_outcome_labels ||= {}
    @review_outcome_labels[outcome] ||= t(
      "admin.reviews.outcomes.#{outcome}",
      **Fsrs::Scheduler::RATINGS.keys.index_with { |name| t("study.grade.#{name}") }
    )
  end

  def review_chip(card, count:, outcome: nil, facets: [], always_count: false)
    outcome_label = outcome && review_outcome_label(outcome)
    title = [t("admin.reviews.kinds.#{card.kind}"), outcome_label, *facets.map { |facet| t("memories.#{facet}") }]
    content = [
      tag.span(card.text, lang: "zh-TW"),
      (tag.span("×#{count}", class: "text-xs tabular-nums text-muted-foreground") if always_count || count > 1),
      (tag.span(outcome_label, class: "sr-only") if outcome_label)
    ]

    link_to(
      safe_join(content.compact),
      review_card_path(card),
      title: title.compact.join(" · "),
      target: "_blank",
      rel: "noopener",
      class: class_names(REVIEW_CHIP_CLASSES, REVIEW_OUTCOME_CLASSES.fetch(outcome || "passed"))
    )
  end

  def country_flag(code)
    code.to_s.each_char.map { |char| (char.ord + REGIONAL_INDICATOR_OFFSET).chr(Encoding::UTF_8) }.join
  end

  def whereabouts(user)
    place = user.country.presence && "#{country_flag(user.country)} #{user.country}"
    [place, user.time_zone.presence].compact.join(" · ")
  end

  def visited_pages(addresses) = Admin::VisitedPages.new(addresses)

  def visited_page_link(page, **options)
    content = safe_join(
      [
        (tag.span(page.short_label, class: "text-foreground") if page.label),
        tag.span(page.path, class: "text-muted-foreground")
      ].compact,
      " "
    )
    title = [page.title, (t("admin_pages.hidden_note") if page.hidden)].compact.join(" — ")
    return tag.span(content, title:, **options) unless page.href

    link_to(content, page.href, title:, target: "_blank", rel: "noopener", **options)
  end
end
