# frozen_string_literal: true

module TextbookHelper
  TEXTBOOK_TABS = %w[texts words grammar characters exercises].freeze

  def textbook_tokens(text, tokens: @tokens.to_h[text.to_s.strip], compact: false)
    return tag.span(text, lang: "zh-TW") if tokens.nil?

    tag.span(lang: "zh-TW") { textbook_token_list(tokens, compact:) }
  end

  def textbook_token_list(tokens, ruby: true, compact: false)
    mandarin_tokens(tokens.compact) { |token| textbook_token(token, ruby:, compact:) }
  end

  def textbook_token(token, ruby: true, compact: false)
    return "" if token.nil?

    @textbook_rendered_tokens ||= {}
    @textbook_rendered_tokens[[token.kind, token.text, token.lexeme&.id, token.chars.map(&:id), ruby,
                               compact]] ||= render(
                                 "shared/reader_token",
                                 token:,
                                 known_ids: @known_ids,
                                 ruby:,
                                 compact:
                               )
  end

  def textbook_prose(text)
    tag.span(lang: "ru") do
      safe_join(
        Textbook::Prose.pieces(text).map { |part, mandarin| mandarin ? textbook_tokens(part, compact: true) : part }
      )
    end
  end

  def textbook_cloze_line(text, offset)
    plain = Textbook::Cloze.plain(text).strip
    Textbook::Cloze.layout(text.strip, @tokens.to_h[plain], offset:)
  end
end
