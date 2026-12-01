# frozen_string_literal: true

module Scans
  module TextFilter
    MAX_LINES = 150
    MAX_LINE = 1000
    MAX_CHARS = 4000
    GAP = "□"
    MANDARIN = /[\p{Han}\p{Bopomofo}]/
    READABLE = /[\p{L}\p{N}]/
    KEPT = {
      mandarin: "\\p{Han}\\p{Bopomofo}ˇˊˋ˙",
      kana: "\\p{Hiragana}\\p{Katakana}ー",
      latin: "\\p{Latin}",
      numbers: "\\p{N}",
      signs: "\\p{Sc}\\p{Sm}",
      ascii: " -~",
      latin_symbols: "¡-¬®-¿",
      punctuation: "‐-‧‰-⁞",
      letterlike: "℀-⅏",
      arrows: "←-⇿",
      shapes: "■-◿★☆",
      cjk_punctuation: "　-〿",
      enclosed: "㈀-㏿",
      fullwidth: "︰-﹏！-･"
    }.freeze
    DROPPED = Regexp.new("[^#{KEPT.values.join}]")
    GAP_RUN = /□(?: *□)+/

    module_function

    def call(lines)
      kept = Array(lines).first(MAX_LINES * 2).filter_map { |line| clean(line) }
      text = trim(fit(trim(kept).first(MAX_LINES))).join("\n")
      text.match?(MANDARIN) ? text : ""
    end

    def clean(line)
      return unless line.is_a?(String)

      folded = line.unicode_normalize(:nfc).gsub(/[[:space:]]+/, " ").strip
      return "" if folded.empty?

      text = folded.gsub(DROPPED, "").gsub(GAP_RUN, GAP).squeeze(" ").strip
      text.first(MAX_LINE) if text.match?(READABLE)
    end

    def trim(lines)
      lines
        .chunk_while { |line, following| line.empty? && following.empty? }
        .map(&:first)
        .drop_while(&:empty?)
        .reverse
        .drop_while(&:empty?)
        .reverse
    end

    def fit(lines)
      room = MAX_CHARS
      lines.each_with_object([]) do |line, kept|
        break kept if room <= 0

        kept << line.first(room)
        room -= line.length + 1
      end
    end
  end
end
