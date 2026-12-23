# frozen_string_literal: true

module PartsOfSpeechHelper
  SEPARABLE = %w[v_sep vp_sep vs_sep].freeze
  SEPARABLE_TOPIC = "separable-verbs"

  def parts_of_speech(lexeme)
    tocfl = lexeme.data["pos"].to_s.split(%r{[/／]}).filter_map do |code|
      key = tocfl_pos_key(code.strip)
      label = tocfl_pos_label(key)
      [label, (SEPARABLE_TOPIC if SEPARABLE.include?(key))] if label
    end

    return tocfl if tocfl.any?

    Array(lexeme.data["pos_moe"]).filter_map { |tag| moe_pos_label(tag) }.map { |label| [label, nil] }
  end

  def tocfl_pos_key(code) = code.tr("-", "_").downcase

  def tocfl_pos_label(key)
    return nil if key.blank?

    I18n.t("pos.tocfl.#{key}", default: nil)
  end

  def moe_pos_label(tag)
    I18n.t("pos.moe.#{tag}", default: nil)
  end
end
