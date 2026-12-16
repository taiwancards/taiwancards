# frozen_string_literal: true

module Huayu
  class MissingReadings
    PATH = AppData.path("huayu/missing_readings.json")
    BLANK = "COALESCE(lexemes.readings ->> 'zhuyin', '') = ''"

    Result = Data.define(:filled, :left) do
      def to_s = "entries given a reading: #{filled}, still without one: #{left}"
    end

    def self.load(path = PATH) = path.exist? ? JSON.parse(path.read) : []

    def initialize(entries: self.class.load, io: $stdout)
      @entries = entries
      @io = io
    end

    def drift? = pending.any?

    def call
      Lexeme.transaction { pending.each { |lexeme, readings| fill(lexeme, readings) } }
      result = Result.new(filled: pending.size, left: blank.count)
      @io.puts(result.to_s)
      result
    end

    private

    def pending
      @pending ||= @entries.group_by { |entry| entry.fetch("kind") }.flat_map do |kind, rows|
        readings = rows.to_h { |row| [row.fetch("text"), row.fetch("readings")] }
        blank.where(kind:).select { |lexeme| readings.key?(lexeme.text) }.map { |lexeme|
          [lexeme, readings[lexeme.text]]
        }
      end
    end

    def blank = Lexeme.where(kind: Lexeme.kinds.keys - %w[sentence phrase grammar]).where(BLANK)

    def fill(lexeme, readings)
      lexeme.update!(readings: readings.first, data: lexeme.data.merge("readings" => readings))
    end
  end
end
