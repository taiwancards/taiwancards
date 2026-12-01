# frozen_string_literal: true

module Huayu
  class CnsReadings
    ROOT = AppData.reference_root.join("corpora/cns11643")
    MAPS = "CNS2UNICODE_Unicode_*.txt"
    PHONETIC = "CNS_phonetic.txt"
    PINYIN = "CNS_pinyin_2.txt"

    def initialize(root: ROOT)
      @root = Pathname(root)
    end

    def available? = @root.join(PHONETIC).file? && @root.join(PINYIN).file? && maps.any?

    def call(characters)
      return {} unless available?

      codes = codes_for(characters.to_h { |char| [format("%04X", char.ord), char] })
      zhuyin = Hash.new { |all, char| all[char] = [] }
      rows(PHONETIC) do |code, value|
        char = codes[code]
        zhuyin[char] << ReadingForms.normalize_zhuyin(value) if char && value.present?
      end

      zhuyin.transform_values { |values| values.uniq.filter_map { |value| reading(value) } }.reject { |_char, list|
        list.empty?
      }
    end

    private

    def maps = @root.glob(MAPS).sort

    def codes_for(wanted)
      maps.each_with_object({}) do |file, codes|
        rows(file.basename.to_s) do |code, hex|
          char = wanted[hex.upcase]
          codes[code] = char if char
        end
      end
    end

    def reading(zhuyin)
      pinyin = pinyin_table[zhuyin]
      {"pinyin" => pinyin, "zhuyin" => zhuyin}.compact_blank if pinyin.present?
    end

    def pinyin_table
      @pinyin_table ||= {}.tap { |table| rows(PINYIN) { |zhuyin, pinyin| table[zhuyin] = pinyin } }
    end

    def rows(name)
      @root.join(name).each_line do |line|
        first, second = line.delete_prefix("﻿").chomp.split("\t")
        yield(first.to_s.strip, second.to_s.strip)
      end
    end
  end
end
