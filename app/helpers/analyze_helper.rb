# frozen_string_literal: true

module AnalyzeHelper
  def analyzer_attributes(tokens_url: nil)
    {
      "data-analyzer-tokens-url-value": tokens_url,
      "data-analyzer-activate-url-value": (reader_activate_path if authenticated?),
      "data-analyzer-login-url-value": login_path,
      "data-analyzer-sign-in-value": t("reader.sign_in_to_save"),
      "data-analyzer-added-value": t("reader.added"),
      "data-analyzer-add-value": t("reader.add"),
      "data-analyzer-parts-value": t("places.parts")
    }
  end

  def analyzer_word(token)
    return {"data-token-key": analyze_token_key(token)} if @token_keys

    {"data-token": analyze_token_payload(token).to_json}
  end

  def analyze_token_key(token) = [token.text, token.zhuyin].compact.join(" ")

  def analyze_token_payload(token)
    lexeme = token.lexeme
    {
      text: token.text,
      pos: lexeme&.data&.dig("pos"),
      zhuyin: token.zhuyin,
      pinyin: token.pinyin,
      meaning: (shown_meaning(lexeme) if lexeme&.meaning),
      audio: audio_url_for(lexeme),
      href: character_or_word_path(token),
      lexemeId: lexeme&.id,
      chars: token.chars.map do |char|
        {
          text: char.text,
          zhuyin: char.spoken_set.first&.dig("zhuyin"),
          meaning: shown_meaning(char)
        }
      end
    }.compact
  end

  def character_or_word_path(token)
    first_han = token.text.each_char.find { |char| char.match?(/\p{Han}/) }
    character_path(first_han) if first_han
  end
end
