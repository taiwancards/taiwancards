# frozen_string_literal: true

module Zhuci
  class ExampleReadings
    HAN = /\A\p{Han}+\z/
    OPEN = "[\\p{L}\\p{N}]"

    def initialize(entry, particles)
      @own = readings_by_form(entry)
      @stack = particles.flat_map { |particle| forms_of(particle) }.uniq
    end

    def call(texts)
      texts = Array(texts)
      Huayu::SentenceReadings.new.call(texts, pins: texts.to_h { |text| [text, pins(text)] })
    end

    def pins(text)
      return [] if @own.empty?

      starts = text.to_enum(:scan, final).flat_map { run(text, Regexp.last_match) }
      starts += text.to_enum(:scan, initial).map { Regexp.last_match.begin(0) }
      starts.uniq.sort.map { |start|
        form = text.match(own, start)[0]
        Huayu::SentenceReadings::Pin.new(range: start...(start + form.length), readings: @own[form])
      }
    end

    private

    def run(text, match)
      starts = []
      at = match.begin(0)
      while at < match.end(0)
        starts << at
        at += text.match(own, at)[0].length
      end

      starts
    end

    def own = @own_pattern ||= /\G#{union(@own.keys)}/

    def final = @final ||= /(?:#{union(@own.keys)})+(?=(?:#{union(@stack)})*(?!#{OPEN}))/

    def initial = @initial ||= /(?<!#{OPEN})#{union(@own.keys)}/

    def union(forms) = Regexp.union(forms.sort_by { |form| -form.length })

    def readings_by_form(entry)
      own = {entry.text => entry.readings}
      Array(entry.data["variants"]).each do |row|
        Finder.forms(row).each do |form|
          readings = variant_readings(entry, row, form)
          own[form] ||= readings if readings
        end
      end

      own.select { |form, readings| form.match?(HAN) && fits?(form, readings) }
    end

    def variant_readings(entry, row, form)
      return row.slice("zhuyin", "pinyin") if row["zhuyin"].present?

      entry.readings if form.length == 1 && entry.text.length == 1
    end

    def fits?(form, readings)
      readings.to_h["pinyin"].present? && readings.to_h["zhuyin"].to_s.split.size == form.length
    end

    def forms_of(particle)
      [particle.text, *Array(particle.data["variants"]).flat_map { |row| Finder.forms(row) }].grep(HAN)
    end
  end
end
