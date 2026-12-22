# frozen_string_literal: true

module PointerHelper
  def pointer_mark(mark, spelling)
    t("pointers.#{mark}_html", spelling:)
  end

  def pointer_summary(lexeme)
    t("pointers.summary_html", words: tag.span(lexeme.pointer_equivalents.join("、"), lang: "zh-TW"))
  end

  def pointer_forms(text)
    ContentCache
      .fetch("pointers/forms") {
        Lexeme.pointer.order(:text).each_with_object({}) do |pointer, forms|
          pointer.pointer_equivalents.each { |word| (forms[word] ||= []) << [pointer.text, pointer.pointer_mark] }
        end
      }
      .fetch(text, [])
  end
end
