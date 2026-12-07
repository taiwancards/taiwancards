# frozen_string_literal: true

module LandingHelper
  GOLD_CARD_URL = "https://goldcard.nat.gov.tw/en"

  def landing_lines(lines, breaks: "sm:block")
    spans = Array(lines).map { |line| tag.span(block_given? ? yield(line) : line, class: breaks) }
    safe_join(spans, Locales.writes_han? ? "" : " ")
  end

  def disclaimer_html
    t(
      "landing.disclaimer_html",
      gold_card: link_to(
        t("landing.gold_card"),
        GOLD_CARD_URL,
        rel: "noopener",
        target: "_blank",
        class: "underline underline-offset-2 hover:text-foreground"
      )
    )
  end

  PRODUCTS = {
    "taiwancards" => "TaiwanCards",
    "duolingo" => "Duolingo",
    "anki" => "Anki",
    "skritter" => "Skritter",
    "pleco" => "Pleco"
  }.freeze

  VERSUS = %w[duolingo anki pleco skritter].freeze

  COMPARISON = [
    [
      "target",
      [:yes, "all_of_it"],
      [:no, "simplified"],
      [:partial, "deck"],
      [:partial, "chinese_wide"],
      [:partial, "chinese_wide"]
    ],
    ["traditional", [:yes, "only"], [:no, nil], [:partial, "deck"], [:yes, nil], [:yes, nil]],
    ["zhuyin", [:yes, "with_pinyin"], [:no, nil], [:partial, "deck"], [:yes, "instead_of_pinyin"], [:yes, nil]],
    [
      "tocfl",
      [:yes, "seven_bands"],
      [:no, "cefr"],
      [:partial, "community_decks"],
      [:partial, "some_decks"],
      [:partial, "community_imports"]
    ],
    ["order", [:yes, "level_freq"], [:yes, "fixed_path"], [:no, nil], [:no, nil], [:no, nil]],
    ["facets", [:yes, "six"], [:no, "one"], [:partial, "if_configured"], [:yes, "four"], [:partial, "configurable"]],
    [
      "tone",
      [:yes, "built_in"],
      [:no, "speech_no_tone"],
      [:no, "addon_no_tone"],
      [:no, "drawn_not_spoken"],
      [:no, nil]
    ],
    ["handwriting", [:yes, nil], [:no, nil], [:partial, "addons"], [:yes, "best_in_class"], [:partial, "lookup_only"]],
    ["placement", [:yes, nil], [:yes, nil], [:no, nil], [:no, nil], [:no, nil]],
    [
      "scheduler",
      [:yes, "fsrs6"],
      [:partial, "proprietary"],
      [:yes, "fsrs_builtin"],
      [:partial, "proprietary"],
      [:partial, "not_published"]
    ],
    [
      "price",
      [:yes, "no_charge"],
      [:partial, "freemium"],
      [:yes, "free_paid_ios"],
      [:no, "per_year"],
      [:partial, "one_time"]
    ]
  ].freeze

  MARKS = {yes: "✓", partial: "±", no: "—"}.freeze

  def comparison_mark(kind)
    MARKS.fetch(kind)
  end

  def comparison_mark_class(kind, own:)
    case kind
    when :yes
      own ? "text-brand" : "text-foreground"
    when :partial
      "text-muted-foreground"
    else
      "text-muted-foreground opacity-60"
    end
  end

  def comparison_own?(index)
    PRODUCTS.keys[index] == "taiwancards"
  end
end
