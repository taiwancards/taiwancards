# frozen_string_literal: true

module Zhuci
  class Guide
    DATA = JsonData.new("huayu/particle_guide.json", default: {}, watch: true)
    SEPARATOR = " / "
    ZHUYIN = /\A\p{Bopomofo}+\z/
    LATIN = /\A[A-Za-z]+\z/

    Pointer = Data.define(:text, :pinyin, :zhuyin, :family, :lessons, :summary, :variants) do
      def anchor = "p-#{text}"
    end

    Cluster = Data.define(:text, :entry, :sense, :sentence, :speech, :gloss)
    Row = Data.define(:forms, :entry, :sense, :lesson, :anchor, :text)
    Section = Data.define(:key, :body, :rows)
    ChatRow = Data.define(:text, :pointer, :zhuyin, :characters, :latin)

    def self.localized(row, key)
      Locales.pick(Locales::STORED.to_h { |code| [code, row["#{key}_#{code}"]] }.compact_blank)
    end

    def self.pointer_for(text)
      new.pointers.find { |pointer|
        pointer.text == text || pointer.variants.any? { |row| Finder.forms(row).include?(text) }
      }
    end

    def initialize(entries = [])
      @entries = entries
    end

    def pointers(family = nil)
      @pointers ||= Array(data["pointers"]).map { |row|
        zhuyin, pinyin = Huayu::SpokenTones.pair(row["text"], row["zhuyin"], row["pinyin"])
        Pointer.new(
          text: row["text"],
          pinyin:,
          zhuyin:,
          family: row["family"],
          lessons: Array(row["lessons"]).filter_map { |slug| Huayu::GrammarLessons.find(slug) },
          summary: self.class.localized(row, "summary"),
          variants: Array(row["variants"])
        )
      }
      family ? @pointers.select { |pointer| pointer.family == family } : @pointers
    end

    def clusters
      @clusters ||= begin
        rows = Array(data["clusters"])
        found = sentences(rows.filter_map { |row| row["sentence"] })
        rows.map { |row|
          Cluster.new(
            text: row["text"],
            entry: row["entry"],
            sense: row["sense"],
            sentence: found[row["sentence"]],
            speech: row["speech"] == true,
            gloss: self.class.localized(row, "gloss")
          )
        }
      end
    end

    def section(key)
      row = Array(data["sections"]).find { |section| section["key"] == key }
      return nil if row.nil?

      body = Array(row["body_#{Locales.key}"].presence || row["body_en"])
      rows = Array(row["rows"]).map { |item|
        Row.new(
          forms: item["forms"],
          entry: item["entry"],
          sense: item["sense"],
          lesson: item["lesson"] && Huayu::GrammarLessons.find(item["lesson"]),
          anchor: item["anchor"],
          text: self.class.localized(item, "text")
        )
      }
      Section.new(key:, body:, rows:)
    end

    def sense_title(entry_text, key)
      entry = @entries.find { |row| row.text == entry_text }
      sense = Array(entry&.data&.dig("senses")).find { |row| row["key"] == key }
      sense && (sense["title_#{Locales.key}"].presence || sense["title_en"])
    end

    def known?(entry_text) = @entries.any? { |row| row.text == entry_text }

    def chat_rows
      owners.filter_map do |text, variants, pointer|
        forms = variants.select { |row| row["chat"] }.flat_map { |row| row["text"].split(SEPARATOR) }
        next if forms.empty?

        zhuyin = forms.grep(ZHUYIN)
        latin = forms.grep(LATIN)
        ChatRow.new(text:, pointer:, zhuyin:, latin:, characters: forms - zhuyin - latin)
      end
    end

    private

    def data = DATA.value

    def owners
      ZhuciController::FAMILIES.flat_map do |family|
        cards = @entries.select { |entry| entry.data["family"] == family }
        cards.map { |entry| [entry.text, Array(entry.data["variants"]), nil] } +
          pointers(family).map { |pointer| [pointer.text, pointer.variants, pointer] }
      end
    end

    def sentences(texts)
      return {} if texts.empty?

      rejected = Huayu::SentenceRejectStore.texts
      Lexeme
        .visible_to(nil)
        .where(kind: :sentence, text: texts)
        .reject { |lexeme| rejected.include?(lexeme.text) }
        .index_by(&:text)
    end
  end
end
