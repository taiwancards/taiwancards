# frozen_string_literal: true

module Lexemes
  class Upserter
    def word(text, readings: {}, meanings: {}, audio_url: nil, pos: nil, source: nil, fill: false)
      upsert(:word, text, readings:, meanings:, audio_url:, data: {"pos" => pos}.compact_blank, source:, fill:)
    end

    def phrase(text, meanings: {}, audio_url: nil, source: nil, data: {})
      upsert(:phrase, text, meanings:, audio_url:, source:, data:)
    end

    def character(text, source: nil)
      upsert(:character, text, source:)
    end

    def find_word(text) = existing(:word, text)

    def link(parent, children, readings: [])
      children.each_with_index do |child, index|
        link = LexemeLink.find_or_initialize_by(parent:, child:, position: index)
        reading = readings[index]
        link.reading = reading if link.reading.blank? && reading.present?
        link.save! if link.new_record? || link.changed?
      end
    end

    def link_characters(lexeme)
      chars = lexeme.text.chars
      characters = chars.filter_map { |char| Lexeme.find_by(kind: Lexeme.kinds[:character], text: char) }
      link(lexeme, characters) if characters.size == chars.size
    end

    def self.headline(lexeme, readings:, meanings:, data:, fill:)
      if fill
        lexeme.readings = lexeme.readings.merge(readings.compact_blank) if lexeme.readings.compact_blank.empty?
        lexeme.meanings = meanings.compact_blank.merge(lexeme.meanings.compact_blank) if meanings.present?
        lexeme.data = data.merge(lexeme.data) if data.present?
      else
        lexeme.readings = lexeme.readings.merge(readings.compact_blank) if readings.present?
        lexeme.meanings = lexeme.meanings.merge(meanings.compact_blank) if meanings.present?
        lexeme.data = lexeme.data.merge(data) if data.present?
      end
    end

    def self.fill?(lexeme, source) = lexeme.page_headline? && Lexeme::PAGE_SOURCES.exclude?(source)

    private

    def upsert(kind, text, readings: {}, meanings: {}, audio_url: nil, data: {}, source: nil, fill: false)
      lexeme = existing(kind, text) || Lexeme.new(kind: Lexeme.kinds[kind], text:)
      self.class.headline(lexeme, readings:, meanings:, data:, fill: fill || self.class.fill?(lexeme, source))
      lexeme.audio_url = audio_url if audio_url.present? && lexeme.audio_url.blank?
      lexeme.add_source(source) if source.present?
      lexeme.save! if lexeme.changed?
      lexeme
    end

    def existing(kind, text)
      kinds = kind == :word ? Lexeme::DICTIONARY_KINDS : [kind]
      Lexeme.where(kind: kinds, text:).order(:kind).first
    end
  end
end
