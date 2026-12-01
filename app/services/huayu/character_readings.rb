# frozen_string_literal: true

module Huayu
  class CharacterReadings
    def initialize(io: $stdout, dictionaries: nil, cns: CnsReadings.new)
      @io = io
      @dictionaries = dictionaries || method(:dictionaries)
      @cns = cns
    end

    def call(scope)
      ids = scope.where(kind: :character).ids
      return 0 if ids.empty?

      @dictionaries.call(Lexeme.where(id: ids))
      bare = Lexeme.where(id: ids).select { |lexeme| lexeme.reading_set.empty? }
      found = @cns.call(bare.map(&:text))
      filled = bare.count { |lexeme| fill(lexeme, found[lexeme.text]) }
      @io.puts("readings from 全字庫 for new characters: #{filled}")
      filled
    end

    private

    def dictionaries(scope)
      ReadingImporter.new(io: @io, scope:).call if ReadingImporter.available?
    end

    def fill(lexeme, readings)
      return false if readings.blank?

      lexeme.update!(readings: readings.first, data: lexeme.data.merge("readings" => readings))
    end
  end
end
