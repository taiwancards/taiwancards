# frozen_string_literal: true

module Huayu
  class GlossReadings
    BREAK = /[[:space:]]*[;；][[:space:]]*/
    COMMA = /([[:space:]]*[,，、;；][[:space:]]*)/
    BRACKET = /([[:space:]]*[(（][^()（）]+[)）])/
    BRACKET_PARTS = /\A([[:space:]]*[(（])(.+)([)）])\z/m
    MARKER = /\A[(（](?<reading>[^()（）,，、]+)(?:[,，、][^()（）]*)?[)）][[:space:]]*/
    HEADING = /\A(?<reading>\p{Latin}+):[[:space:]]*/
    HEADINGS = /((?:\A|(?<=; )|(?<=；))\p{Latin}+:[[:space:]]*)/
    WORD = /\p{Latin}+/
    AFTER_HAN = /((?<=\p{Han})[[:space:]]*-?\p{Latin}+(?:[ '’\-]\p{Latin}+)*)/
    BOPOMOFO = /\A[\p{Bopomofo}ˊˇˋ˙ ]+\z/
    TONED = /[āáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜ]/
    TONED_ONLY_IN_PINYIN = /[āǎēěīǐōǒūǔǖǘǚǜ]/
    TONED_LANGUAGES = %w[vi].freeze
    CUT_NOTE = /(?<=[^[:space:]])[[:space:];；,，]*[(（][^()（）]*\.{3}\z/

    Reading = Data.define(:zhuyin, :pinyin)
    Note = Data.define(:pieces)

    def initialize(lexeme = nil, locale: I18n.locale)
      @lexeme = lexeme
      @toned = TONED_LANGUAGES.include?(locale.to_s) ? TONED_ONLY_IN_PINYIN : TONED
    end

    def pieces(gloss)
      alternating(gloss.to_s, BRACKET, -> (text) { headed(text) }) { |bracket| bracketed(bracket) }
    end

    def marked(gloss) = html(pieces(gloss)).html_safe

    def shortened(gloss, limit) = marked(gloss.to_s.truncate(limit).sub(CUT_NOTE, "..."))

    def plain(gloss, system) = written(pieces(gloss), system).strip

    def of_main_reading(gloss, except: [])
      gloss = gloss.to_s
      senses = main_senses(gloss.split(BREAK)) - except
      senses.join(gloss.include?("；") ? "；" : "; ")
    end

    private

    def html(pieces)
      pieces
        .map { |piece|
          case piece
          when Note
            "<span class=\"gloss-note\">#{html(piece.pieces)}</span>"
          when Reading
            "<span class=\"gloss-zhuyin\" lang=\"zh-TW\">#{ERB::Util.html_escape(piece.zhuyin)}</span>" +
              "<span class=\"gloss-pinyin\" lang=\"zh-Latn\">#{ERB::Util.html_escape(piece.pinyin)}</span>"
          else
            ERB::Util.html_escape(piece)
          end
        }
        .join
    end

    def written(pieces, system)
      pieces
        .map { |piece|
          case piece
          when Note
            written(piece.pieces, system) if system
          when Reading
            piece.public_send(system)
          else
            piece
          end
        }
        .join
    end

    def alternating(text, pattern, plain = -> (part) { [part] })
      text
        .split(pattern)
        .each_with_index
        .flat_map { |part, index| index.odd? ? yield(part) : plain.call(part) }
        .reject { |piece| piece == "" }
    end

    def headed(text)
      alternating(text, HEADINGS) do |heading|
        reading = reading_of(heading[WORD])
        reading ? Note.new(pieces: [reading, heading.sub(WORD, "")]) : heading
      end
    end

    def bracketed(bracket)
      open, body, close = bracket.match(BRACKET_PARTS).captures
      parts = body.split(COMMA).each_with_index.map { |part, index| index.even? ? part_pieces(part) : [part] }
      hidden = parts.each_slice(2).map { |pieces, _| pieces in [Note] }
      return Note.new(pieces: [open, *parts.flatten.flat_map { |piece| bare(piece) }, close]) if hidden.all?

      [open, *parts.each_with_index.flat_map { |pieces, index| separated(pieces, index, hidden) }, close]
    end

    def bare(piece) = piece.is_a?(Note) ? piece.pieces : [piece]

    def separated(pieces, index, hidden)
      return pieces if index.even?

      left = index / 2
      hidden[left + 1] || hidden[..left].all? ? [Note.new(pieces:)] : pieces
    end

    def part_pieces(part)
      reading = reading_of(part)
      return [Note.new(pieces: [reading])] if reading

      after_han = alternating(part, AFTER_HAN) { |run| after_han(run) || run }
      return after_han if after_han.any?(Note)

      prose = alternating(part, toned_run) { |run| reading_in_prose(run) || run }
      prose.any?(Reading) ? [Note.new(pieces: prose)] : [part]
    end

    def after_han(run)
      lead, text = run.match(/\A([[:space:]]*)(.+)\z/m).captures
      reading = reading_of(text.delete_prefix("-"))
      Note.new(pieces: [lead, reading.with(pinyin: text)]) if reading&.pinyin&.match?(@toned)
    end

    def toned_run
      word = /\p{Latin}*#{@toned}\p{Latin}*/
      @toned_run ||= /((?<![\p{L}\-])#{word}(?:[ '’]#{word})*(?![\p{L}\-]))/
    end

    def reading_in_prose(run) = run.length > 1 ? reading_of(run) : known_reading(run)

    def reading_of(text)
      return pinyin_of(text)&.then { |pinyin| Reading.new(zhuyin: text, pinyin:) } if text.match?(BOPOMOFO)

      known_reading(text) ||
        Zhuyin.from_pinyin(text.split.all? { |word| word.match?(@toned) } ? text : nil)&.then { |zhuyin|
          Reading.new(zhuyin:, pinyin: text) if zhuyin.split.all? { |syllable| spoken?(syllable) }
        }
    end

    def spoken?(syllable) = [syllable, syllable.delete("˙")].any? { |form| CnsVoice.table.key?(form) }

    def known_reading(text) = known[text.delete(" ")]&.then { |zhuyin| Reading.new(zhuyin:, pinyin: text) }

    def pinyin_of(zhuyin)
      syllables = zhuyin.split.map { |syllable| syllable_pinyin(syllable) }
      syllables.join(" ") if syllables.any? && syllables.all?
    end

    def syllable_pinyin(syllable)
      key = CnsVoice.table[syllable]
      return ReadingForms.marked_pinyin(key[/\A\D+/].tr("v", "ü"), key[/\d/]&.to_i || 1) if key

      CnsVoice.table[syllable.delete("˙")]&.then { |full| full[/\A\D+/].tr("v", "ü") } if syllable.include?("˙")
    end

    def main_senses(senses)
      groups = grouped(senses)
      others = groups.keys - [nil, main]
      return groups[main] if groups.keys.compact.first == main

      groups.except(*others).values.flatten(1)
    end

    def grouped(senses)
      reading = nil
      senses.each_with_object({}) do |sense, groups|
        marker = sense.match(MARKER) || sense.match(HEADING)
        marked = marker && reading_of(marker[:reading])&.zhuyin
        reading = marked if marked
        (groups[noted(sense) || reading] ||= []) << (marked ? marker.post_match : sense)
      end
    end

    def noted(sense)
      sense
        .scan(BRACKET)
        .flatten
        .flat_map { |note| note.scan(WORD) }
        .filter_map { |word| zhuyin_in_prose(word) }
        .first
    end

    def main = @main ||= @lexeme.readings["zhuyin"]

    def zhuyin_in_prose(word) = (known[word] if word.match?(@toned))

    def known
      @known ||= [@lexeme&.readings, *@lexeme&.reading_set].each_with_object({}) do |reading, found|
        pinyin, zhuyin = reading.to_h.values_at("pinyin", "zhuyin")
        found[pinyin.delete(" ")] = zhuyin if pinyin.present? && zhuyin.present?
      end
    end
  end
end
