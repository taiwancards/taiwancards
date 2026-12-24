# frozen_string_literal: true

module ShowcaseHelper
  WORD = "group/word relative isolate inline-flex min-h-11 min-w-11 items-center justify-center rounded-xl px-1.5"
  CHIP = "absolute inset-0.5 -z-10 rounded-[0.625rem]"
  PLAIN = "bg-foreground/[0.06] transition-colors group-hover/word:bg-foreground/[0.12]"

  def showcase_word(token, marked:)
    content = zhuyin_ruby(token.text, token.zhuyin)
    return content if token.lexeme.nil?

    link_to(
      safe_join(
        [showcase_chip(PLAIN, :motion_chip), (showcase_chip("bg-brand-soft", :motion_light) if marked), content].compact
      ),
      lexeme_page_path(token.lexeme),
      title: titled_meaning(token.lexeme),
      class: class_names(WORD, "text-brand" => marked),
      data: {word: (token.text if marked)}
    )
  end

  private

  def showcase_chip(css, name) = tag.span(class: [CHIP, css], aria: {hidden: true}, data: {name => ""})
end
