# frozen_string_literal: true

module Huayu
  class TbclListBuilder
    SOURCE = "dictionaries/sources/moe/word_table_13290_202611.xlsx"
    TARGET = "huayu/school_levels.json"
    MAIN_SHEET = 0
    AFFIX_SHEET = 1
    EXTENDED_SHEET = 2
    SLASH = %r{\s*[／/]\s*}
    VARIANT_SPLIT = /[、,，]/
    LEVEL = /\A(\p{Han}+)\s*第(\d\*?)級\z/
    HAN = /\A\p{Han}+\z/
    SPOKEN = /\s*[(（]變[)）]\s*/

    Result = Data.define(:rows, :report, :counts)

    def initialize(source: AppData.path(SOURCE), target: AppData.path(TARGET))
      @source = Pathname(source)
      @target = Pathname(target)
    end

    def call
      require "roo"

      book = Roo::Excelx.new(@source.to_s)
      report = []
      words = []
      counts = Hash.new(0)

      [[MAIN_SHEET, nil], [EXTENDED_SHEET, 2]].each do |sheet, appendix|
        each_row(book, sheet) do |cells|
          entries = expand(cells, appendix:)
          words.concat(entries)
          report << report_row(sheet, cells, entries)
          tally(counts, cells, entries, appendix)
        end
      end

      each_row(book, AFFIX_SHEET) do |cells|
        report <<
          {
            sheet: AFFIX_SHEET,
            serial: cells[0],
            entry: cells[1].to_s,
            level: cells[2].to_s,
            outcome: "affix",
            forms: ""
          }
        counts[:affix_rows] += 1
      end

      rows = hanzi_rows + words
      counts[:word_rows] = words.size
      counts[:forms] = words.map { |row| row["traditional"] }.uniq.size
      Result.new(rows:, report:, counts: counts.sort.to_h)
    end

    def write(result)
      @target.write(JSON.pretty_generate(result.rows, indent: " "))
    end

    private

    def each_row(book, index)
      sheet = book.sheet(book.sheets[index])
      (2..sheet.last_row).each do |line|
        cells = sheet.row(line)
        next if cells[1].to_s.strip.empty?

        yield cells
      end
    end

    def hanzi_rows
      return [] unless @target.exist?

      JSON.parse(@target.read).select { |row| row["source"] == "hanzi" }
    end

    def expand(cells, appendix:)
      level = level_label(cells[2])
      forms = split_forms(cells[1])
      readings = aligned(forms, split(cells[3]), split(cells[4]))
      variants = variant_groups(cells[5], forms.size)
      category = cells[6].to_s.strip.presence if appendix

      forms.each_with_index.flat_map do |(text, homograph), index|
        mains = readings[index].map { |reading| entry(text, level, reading, homograph:, appendix:, category:) }
        alternates = variants[index].flat_map do |variant|
          readings[index].map do |reading|
            entry(variant, level, reading, homograph:, appendix:, category:, variant_of: text)
          end
        end

        mains + alternates
      end
    end

    def entry(text, level, reading, homograph:, appendix:, category:, variant_of: nil)
      zhuyin, pinyin = reading
      {
        "traditional" => text,
        "level" => level,
        "source" => "word",
        "pinyin" => pinyin.first,
        "zhuyin" => zhuyin.first,
        "spoken_pinyin" => pinyin[1],
        "spoken_zhuyin" => zhuyin[1],
        "homograph" => homograph,
        "variant_of" => variant_of,
        "appendix" => appendix,
        "category" => category
      }.compact
    end

    def level_label(value)
      match = value.to_s.strip.match(LEVEL)
      raise ArgumentError, "unknown level #{value.inspect}" if match.nil?

      "#{match[1]}-第#{match[2]}級"
    end

    def split_forms(value)
      value.to_s.strip.split(SLASH).map do |part|
        homograph = part[/\d+\z/]&.to_i
        text = part.sub(/\d+\z/, "").strip
        raise ArgumentError, "not a word #{value.inspect}" unless text.match?(HAN)

        [text, homograph]
      end
    end

    def split(value)
      value.to_s.strip.split(SLASH).map(&:squish).reject(&:empty?).map { |part| part.split(SPOKEN, 2) }
    end

    def aligned(forms, zhuyin, pinyin)
      pairs = zhuyin.zip(pinyin)
      return forms.map { [pairs.first] } if pairs.size == 1
      return forms.each_index.map { |index| [pairs[index]] } if pairs.size == forms.size
      return [pairs] if forms.size == 1

      raise ArgumentError, "readings do not align with #{forms.map(&:first).join("／")}"
    end

    def variant_groups(value, size)
      return Array.new(size) { [] } if value.to_s.strip.empty?

      parts = value.to_s.strip.split(SLASH)
      groups = parts.size == size ? parts : [parts.join("、")] + Array.new(size - 1, "")
      raise ArgumentError, "variants do not align: #{value}" if groups.size != size

      groups.map { |group|
        group.split(VARIANT_SPLIT).map(&:strip).reject(&:empty?).map { |form| form.sub(/\d+\z/, "") }
      }
    end

    def report_row(sheet, cells, entries)
      forms = entries.map { |row|
        [row["traditional"], row["pinyin"], row["variant_of"] && "variant"].compact.join(" ")
      }
      outcome = if entries.any? { |row| row["homograph"] }
        "homograph"
      elsif split_forms(cells[1]).size > 1
        "slash"
      elsif entries.any? { |row| row["variant_of"] }
        "variant"
      elsif entries.map { |row| row["pinyin"] }.uniq.size > 1
        "readings"
      else
        "plain"
      end

      {sheet:, serial: cells[0], entry: cells[1].to_s, level: cells[2].to_s, outcome:, forms: forms.join("; ")}
    end

    def tally(counts, cells, entries, appendix)
      key = appendix ? :extended_rows : :main_rows
      counts[key] += 1
      counts[:"#{key}_level_#{level_label(cells[2])[/\d\*?/]}"] += 1
      counts[:homograph_rows] += 1 if entries.any? { |row| row["homograph"] }
      counts[:slash_rows] += 1 if split_forms(cells[1]).size > 1
      counts[:variant_rows] += 1 if cells[5].to_s.strip.present?
      counts[:variant_forms] += entries.count { |row| row["variant_of"] }
    end
  end
end
