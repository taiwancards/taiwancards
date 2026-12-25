# frozen_string_literal: true

module LexemeGridHelper
  def lexeme_cards(lexemes, shared: false)
    draw = -> { lexemes.map { |lexeme| [lexeme_page_path(lexeme), render("shared/lexeme_card", lexeme:).to_str] } }
    return draw.call unless shared && controller.perform_caching && !Offline.rendering?

    stamp = Digest::SHA256.hexdigest(lexemes.map { |lexeme| [lexeme.id, lexeme.updated_at.to_f] }.to_json)
    ContentCache.fetch_large("lexeme_cards", I18n.locale, stamp) { draw.call }
  end
end
