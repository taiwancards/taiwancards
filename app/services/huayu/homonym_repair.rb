# frozen_string_literal: true

module Huayu
  class HomonymRepair
    OVERRIDES = "huayu/gloss_overrides.json"
    RU_GLOSSES = "huayu/ru_glosses.json"
    SCHOOL_LEVELS = "huayu/school_levels.json"
    CEDICT = "dictionaries/cedict.json"
    STORED_SENSE_LOCALES = SenseGlossStore::Entry.members.map(&:to_s) - %w[word zh]

    Result = Data.define(:lexemes, :restored, :removed, :readings, :keys, :senses_restored, :senses_cleared) do
      def to_s
        "homonyms repaired: #{lexemes} lexemes · headlines restored #{restored}, removed #{removed} · " \
          "readings #{readings} · page values dropped #{keys} · senses restored #{senses_restored}, " \
          "cleared #{senses_cleared}"
      end
    end

    def initialize(io: $stdout, root: nil, textbook: nil)
      @io = io
      @root = root && Pathname(root)
      @textbook = textbook
    end

    def drift? = candidates.any? { |lexeme| damaged?(lexeme) }

    def call
      counts = Hash.new(0)
      candidates.each do |lexeme|
        next unless damaged?(lexeme)

        counts[:lexemes] += 1
        repair_senses(lexeme, counts)
        repair_meanings(lexeme, counts)
        repair_readings(lexeme, counts)
        repair_data(lexeme, counts)
        lexeme.save! if lexeme.changed?
      end

      result = Result.new(**Result.members.index_with { |key| counts[key] })
      @io.puts(result.to_s)
      result
    end

    def gaps
      Locales::STORED.to_h do |key|
        texts = Lexeme.with_page_side.order(:text).select { |lexeme| lexeme.meanings[key].blank? }.map(&:text)
        [key, texts]
      end
    end

    private

    def candidates
      @candidates ||= Lexeme.with_page_side.where(kind: Lexeme::DICTIONARY_KINDS).includes(:senses).order(:id).to_a
    end

    def page(lexeme) = lexeme.data[Lexeme::PAGE_KEY]

    def page_gloss(lexeme, key) = page(lexeme).fetch("meanings", {})[key].presence

    def damaged?(lexeme)
      page_meanings = page(lexeme).fetch("meanings", {}).compact_blank
      return true if page_meanings.any? { |key, gloss| stray_meaning?(lexeme, key, gloss) }
      if lexeme.senses.any? { |sense| page_meanings.any? { |key, gloss| stray_sense?(lexeme, sense, key, gloss) } }
        return true
      end

      return true if stale_keys(lexeme).any?

      !restored_reading(lexeme).nil?
    end

    def repair_senses(lexeme, counts)
      lexeme.senses.each do |sense|
        meanings = sense.meanings.dup
        sense.meanings.each_key do |key|
          gloss = page_gloss(lexeme, key)
          next if gloss.nil? || !stray_sense?(lexeme, sense, key, gloss)

          fresh = sense_gloss(lexeme.text, sense.gloss_zh, key)
          if fresh.present? && fresh != gloss
            meanings[key] = fresh
            counts[:senses_restored] += 1
          else
            meanings.delete(key)
            counts[:senses_cleared] += 1
          end
        end

        sense.update!(meanings:) if meanings != sense.meanings
      end
    end

    def repair_meanings(lexeme, counts)
      meanings = lexeme.meanings.dup
      lexeme.meanings.each_key do |key|
        gloss = page_gloss(lexeme, key)
        next if gloss.nil? || !stray_meaning?(lexeme, key, gloss)

        fresh = headline_chain(lexeme, key).find { |value| value.present? && value != gloss }
        if fresh
          meanings[key] = fresh
          counts[:restored] += 1
        else
          meanings.delete(key)
          counts[:removed] += 1
        end
      end

      lexeme.meanings = meanings
    end

    def stray_meaning?(lexeme, key, gloss) = lexeme.meanings[key] == gloss

    def stray_sense?(lexeme, sense, key, gloss)
      return false unless sense.meanings[key] == gloss

      lexeme.senses.one? || sense_gloss(lexeme.text, sense.gloss_zh, key) != gloss
    end

    def repair_readings(lexeme, counts)
      fresh = restored_reading(lexeme)
      return if fresh.nil?

      lexeme.readings = lexeme.readings.merge(fresh)
      counts[:readings] += 1
    end

    def repair_data(lexeme, counts)
      keys = stale_keys(lexeme)
      return if keys.empty?

      lexeme.data = lexeme.data.except(*keys)
      counts[:keys] += keys.size
    end

    def stale_keys(lexeme)
      side = page(lexeme)
      Lexeme::PAGE_DESCRIPTIONS.select { |key|
        lexeme.data.key?(key) && side.key?(key) && lexeme.data[key] == side[key]
      }
    end

    def restored_reading(lexeme)
      own = lexeme.readings["pinyin"].to_s
      side = page(lexeme).fetch("readings", {})["pinyin"].to_s
      return nil if own.empty? || plain(own) != plain(side)
      return nil if said_so_alone?(lexeme.text, side)

      fresh = reading_candidate(lexeme)
      return nil if fresh.nil? || plain(fresh["pinyin"]) == plain(side) || fresh["pinyin"] == own

      fresh
    end

    def said_so_alone?(text, pinyin)
      return false unless text.length == 1

      character = Lexeme.find_by(kind: :character, text:)
      character.present? && character.reading_set.any? { |reading| plain(reading["pinyin"]) == plain(pinyin) }
    end

    def reading_candidate(lexeme)
      listed = Array(lexeme.data["readings"]).find { |row| row.is_a?(Hash) && row["pinyin"].present? }
      return listed.slice("pinyin", "zhuyin").compact_blank if listed

      pinyin = school_pinyin[lexeme.text] || textbook.dig(lexeme.text, "pinyin") || cedict.dig(lexeme.text, "pinyin")
      return nil if pinyin.blank?

      {"pinyin" => pinyin, "zhuyin" => Zhuyin.from_pinyin(pinyin).presence}.compact
    end

    def plain(pinyin) = pinyin.to_s.gsub(/[[:space:]]+/, "")

    def headline_chain(lexeme, key)
      text = lexeme.text
      [
        overrides.dig(text, key),
        textbook.dig(text, key),
        gloss_file(key)[text],
        lexeme.senses.first&.meanings&.dig(key)
      ].map { |value| value.to_s.strip }
    end

    def sense_gloss(text, gloss_zh, key)
      if STORED_SENSE_LOCALES.include?(key)
        entry = sense_store.dig(text, gloss_zh) || sense_store.dig(text, ConcisedMarkup.definition(gloss_zh))
        return entry&.public_send(key).to_s.strip.presence
      end

      senses = locale_store(key).fetch("senses", {}).fetch(text, {})
      cleaned = senses.to_h { |zh, value| [ConcisedMarkup.definition(zh), value] }
      (senses[gloss_zh].presence || cleaned[ConcisedMarkup.definition(gloss_zh)]).to_s.strip.presence
    end

    def path(relative) = @root ? @root.join(relative) : AppData.path(relative)

    def json(relative, fallback = {})
      file = path(relative)
      file.exist? ? JSON.parse(file.read) : fallback
    end

    def overrides = @overrides ||= json(OVERRIDES)

    def gloss_file(key)
      @gloss_files ||= {}
      @gloss_files[key] ||= if key == "ru"
        json(RU_GLOSSES)
      elsif key == Locales::DEFAULT
        {}
      else
        locale_store(key).fetch("lexemes", {})
      end
    end

    def locale_store(key)
      @locale_stores ||= {}
      @locale_stores[key] ||= json("huayu/#{Locales.key(key)}_glosses.json")
    end

    def sense_store
      @sense_store ||= SenseGlossStore.read.each_with_object({}) do |entry, index|
        (index[entry.word] ||= {})[entry.zh] = entry
        (index[entry.word][ConcisedMarkup.definition(entry.zh)] ||= entry) if entry.zh.present?
      end
    end

    def school_pinyin
      @school_pinyin ||= json(SCHOOL_LEVELS, []).each_with_object({}) do |row, index|
        text = row["traditional"].to_s.strip
        index[text] ||= row["pinyin"].presence if text.present?
      end
    end

    def cedict = @cedict ||= json(CEDICT)

    def textbook
      @textbook ||= TextbookLesson.ordered.each_with_object({}) do |lesson, index|
        lesson.vocabulary.each do |entry|
          Textbook::Spellings.of(entry["traditional"]).each do |text|
            row = entry.merge(entry.dig("variants", text) || {})
            index[text] ||= {
              "en" => row["meaning"].presence,
              "ru" => row["meaning_ru"].presence,
              "pinyin" => (row["pinyin"].presence unless row["pinyin"].to_s.include?("/"))
            }.compact
          end
        end
      end
    end
  end
end
