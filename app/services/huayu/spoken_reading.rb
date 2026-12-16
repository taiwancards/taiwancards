# frozen_string_literal: true

module Huayu
  module SpokenReading
    NEUTRAL = "˙"
    WORD_KINDS = %w[word collocation measure_word].freeze
    SPLITS = {"都會" => %w[都 會]}.freeze
    DISTRICT = "區"
    COMMON_NOUN = /\A\p{Ll}/
    INSIDE_WORDS = {
      "和" => {"pinyin" => "hé", "zhuyin" => "ㄏㄜˊ"}.freeze,
      "個" => {"pinyin" => "gè", "zhuyin" => "ㄍㄜˋ"}.freeze,
      "應" => {"pinyin" => "yìng", "zhuyin" => "ㄧㄥˋ"}.freeze,
      "給" => {"pinyin" => "jǐ", "zhuyin" => "ㄐㄧˇ"}.freeze,
      "處" => {"pinyin" => "chù", "zhuyin" => "ㄔㄨˋ"}.freeze
    }.freeze

    CONTEXTS = {
      "處" => {
        usual: {"pinyin" => "chù", "zhuyin" => "ㄔㄨˋ"}.freeze,
        other: {"pinyin" => "chǔ", "zhuyin" => "ㄔㄨˇ"}.freeze,
        before: %w[
          可
          者
          應
          應該
          須
          需
          條
          規定
          所
          得
          酌
          論
          依法
          罰
          併
          並
          將
          仍
          研
          雖
          正
          泰然
          求
          核
          妥
          還是
          只能
          必須
        ]
          .to_set,
        after: %w[
          新臺幣
          新台幣
          臺幣
          台幣
          萬
          元
          罰
          罰鍰
          罰金
          罰款
          有期徒刑
          無期徒刑
          徒刑
          拘役
          拘留
          死刑
          最高
          逆境
          困境
          順境
          亂世
        ]
          .to_set
      }.freeze,
      "盛裝" => {
        usual: {"pinyin" => "shèng zhuāng", "zhuyin" => "ㄕㄥˋ ㄓㄨㄤ"}.freeze,
        other: {"pinyin" => "chéng zhuāng", "zhuyin" => "ㄔㄥˊ ㄓㄨㄤ"}.freeze,
        before: %w[容器 瓶子 塑膠袋 袋子 杯子 碗 盒子 罐子].to_set,
        after: %w[
          飲品
          飲料
          飲用水
          食品
          食物
          熱食
          熱飲
          冷飲
          液體
          高溫
          熱
          湯
          水
          酒
          酒精
          茶
          油
        ]
          .to_set
      }.freeze
    }.freeze

    module_function

    def in_context(tokens, index)
      choice = CONTEXTS[tokens[index]]
      return nil if choice.nil? || tokens.one?

      other = (index.positive? && choice[:before].include?(tokens[index - 1])) ||
        choice[:after].include?(tokens[index + 1])
      other ? choice[:other] : choice[:usual]
    end

    def lexemes_for(texts)
      Lexeme.where(kind: TextAnalyzer::TOKEN_KINDS, text: texts.uniq).order(:id).group_by(&:text)
    end

    def pick(lexemes, standalone: true)
      known = Array(lexemes).select { |lexeme| lexeme.readings["pinyin"].present? }
      return nil if known.empty?

      word = WORD_KINDS.lazy.filter_map { |kind| known.find { |lexeme| lexeme.kind == kind } }.first
      return word&.readings if known.first.text.length > 1

      character = known.find(&:character?)
      return INSIDE_WORDS[character&.text] || character&.readings || word&.readings unless standalone
      return word.readings if word&.readings&.dig("zhuyin").to_s.start_with?(NEUTRAL)

      (character || word)&.readings
    end

    def word?(lexemes)
      Array(lexemes).any? { |lexeme| lexeme.word? && lexeme.readings["pinyin"].to_s.match?(COMMON_NOUN) }
    end

    def resplit(tokens)
      tokens.each_with_index.flat_map do |token, index|
        parts = SPLITS[token]
        next [token] if parts.nil? || tokens[index + 1]&.start_with?(DISTRICT)

        parts
      end
    end

    def pieces(text, known)
      found = []
      from = 0
      while from < text.length
        size = (text.length - from).downto(2).find { |length| known.call(text[from, length]) } || 1
        found << text[from, size]
        from += size
      end

      found
    end

    def substrings(text)
      (0...text.length).flat_map { |from| (2..(text.length - from)).map { |size| text[from, size] } }
    end
  end
end
