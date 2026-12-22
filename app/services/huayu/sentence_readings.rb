# frozen_string_literal: true

module Huayu
  class SentenceReadings
    HAN = /\p{Han}/
    Line = Data.define(:zhuyin, :pinyin)
    Pin = Data.define(:range, :readings)

    def initialize(analyzer: TextAnalyzer.new)
      @analyzer = analyzer
    end

    def call(sentences, pins: {})
      texts = Array(sentences).map(&:to_s).uniq.reject(&:blank?)
      return {} if texts.empty?

      chunks = texts.map { |text| SpokenReading.resplit(@analyzer.segment(text)) }
      cuts = texts.zip(chunks).map { |text, tokens| cut(text, tokens, Array(pins[text])) }
      preload(chunks.flatten + cuts.flatten.grep(String))
      texts.zip(cuts).to_h { |text, parts| [text, compose(text, settle(parts))] }
    end

    private

    def cut(text, tokens, pins)
      whole = tokens.map { |token| [[nil, token]] }
      return whole if pins.empty?

      owners = Array.new(text.length)
      pins.each { |pin| pin.range.each { |index| owners[index] = pin } }
      from = 0
      tokens.map do |token|
        start = text.index(token, from)
        return whole if start.nil?

        from = start + token.length
        (start...from).chunk_while { |a, b| owners[a].equal?(owners[b]) }.map { |run|
          [owners[run.first], text[run.first, run.size]]
        }
      end
    end

    def settle(cuts)
      cuts
        .flat_map { |parts|
          agrees?(parts) ? [parts.sum("") { |_, piece| piece }] : parts.map { |pin, piece| pin || piece }
        }
        .chunk_while { |a, b| a.is_a?(Pin) && a.equal?(b) }
        .map(&:first)
    end

    def agrees?(parts)
      return true if parts.none?(&:first)
      return false if parts.size == 1 || parts.any? { |pin, piece| pin && pin.range.size != piece.length }

      token = parts.sum("") { |_, piece| piece }
      syllables = reading_for(token).first.split
      return false unless syllables.size == token.length

      at = 0
      parts.all? do |pin, piece|
        same = pin.nil? || syllables[at, piece.length] == first_variant(pin.readings["zhuyin"].to_s).split
        at += piece.length
        same
      end
    end

    def compose(text, tokens)
      readings = SpokenReading.in_context(text, tokens.map { |token| token.is_a?(Pin) ? text[token.range] : token })
      pairs = tokens.each_with_index.map do |token, index|
        token.is_a?(Pin) ? read(token.readings) : spelled(token, readings[index])
      end

      pairs = said(text, tokens, pairs)

      Line.new(
        zhuyin: pairs.map(&:first).join(" ").squeeze(" ").strip,
        pinyin: pairs.map(&:last).join(" ").squeeze(" ").strip
      )
    end

    def said(text, tokens, pairs)
      return pairs unless SpokenTones.changing?(text)

      units = tokens.zip(pairs).map do |token, (zhuyin, pinyin)|
        [token.is_a?(Pin) ? text[token.range] : token, {"zhuyin" => zhuyin, "pinyin" => pinyin}]
      end

      units.zip(SpokenTones.across(text, units)).map do |(unit, reading), tones|
        SpokenTones.respell(unit, reading, tones).values_at("zhuyin", "pinyin")
      end
    end

    def spelled(token, readings = nil)
      name = named(token)
      return read(name) if name

      zhuyin, pinyin = read(readings) || reading_for(token)
      [zhuyin, PinyinSpelling.call(token, pinyin)]
    end

    def named(token) = (SpokenReading.unlisted(token) if spoken(token).nil?)

    def reading_for(token)
      return [token, token] unless token.match?(HAN)

      read(spoken(token)) || read(named(token)) || spell(token)
    end

    def spoken(text, standalone: true) = SpokenReading.pick(@lexemes.fetch(text, []), standalone:)

    def read(readings)
      zhuyin = readings&.dig("zhuyin")
      return nil if zhuyin.blank?

      [first_variant(zhuyin), first_variant(readings["pinyin"].to_s)]
    end

    def first_variant(reading) = reading.split(" / ").first.to_s

    def spell(token)
      pairs = SpokenReading
        .pieces(token, -> (text) { SpokenReading.word?(@lexemes[text]) })
        .map { |piece| read(spoken(piece, standalone: piece.length > 1)) }
      [
        pairs.map { |pair| pair&.first || "•" }.join(" "),
        pairs.map { |pair| pair&.last || "?" }.join
      ]
    end

    def known?(text) = spoken(text).present?

    def preload(tokens)
      wanted = (tokens + tokens.flat_map(&:chars)).uniq.select { |text| text.match?(HAN) }
      @lexemes = SpokenReading.lexemes_for(wanted)
      unknown = tokens.uniq.select { |token| token.length > 1 && token.match?(HAN) && !known?(token) }
      inside = unknown.flat_map { |token| SpokenReading.substrings(token) }.uniq - @lexemes.keys
      @lexemes.merge!(SpokenReading.lexemes_for(inside)) if inside.any?
    end
  end
end
