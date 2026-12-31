# frozen_string_literal: true

module NaturalizationHelper
  def naturalization_tabs
    [
      [t("naturalization.tabs.routes"), naturalization_path],
      [t("naturalization.tabs.written"), naturalization_bank_path(bank: "written"), @bank == "written"],
      [t("naturalization.tabs.oral"), naturalization_bank_path(bank: "oral"), @bank == "oral"],
      [t("naturalization.tabs.test"), naturalization_test_path, %w[test result].include?(action_name)]
    ]
  end

  def naturalization_reading(tokens)
    mandarin_tokens(tokens) do |token|
      zhuyin = drill_token_zhuyin(token)
      zhuyin ? zhuyin_ruby(token.text, zhuyin, context: :text) : token.text
    end
  end

  def naturalization_sources(keys)
    links = keys.map do |key|
      source = Huayu::Naturalization.source(key)
      link_to(
        source["title"],
        source["url"],
        target: "_blank",
        rel: "noopener",
        class: "inline-flex min-h-11 items-center underline underline-offset-2 hover:text-foreground mouse:min-h-0"
      )
    end

    tag.p(safe_join(links, " "), class: "flex flex-wrap gap-x-3 text-xs text-muted-foreground", lang: "zh-TW")
  end

  def naturalization_note(note)
    pieces = HanScript.parse(Locales.pick(note)).pieces.map { |text, mandarin|
      mandarin ? tag.span(text, lang: "zh-TW") : text
    }
    tag.span(safe_join(pieces), lang: notice_lang(note))
  end

  def naturalization_print_note(question)
    differences = question.print_differences
    return if differences.empty?

    safe_join(
      differences.map { |char, printed, said|
        tag.span("#{char} #{printed} → #{said}", class: "zhuyin whitespace-nowrap", lang: "zh-TW")
      },
      "　"
    )
  end
end
