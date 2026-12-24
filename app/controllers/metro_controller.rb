# frozen_string_literal: true

class MetroController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable

  def show
    @cities = Huayu::MetroMap.cities
    @words = Lexeme
      .where(kind: Lexeme::DICTIONARY_KINDS, text: @cities.flat_map(&:stations).filter_map(&:word))
      .visible_to(current_user)
      .index_by(&:text)
    @cards = @cities.to_h { |city| [city.key, city.stations.to_h { |station| [station.key, card_for(station)] }] }
  end

  private

  def card_for(station)
    word = @words[station.word]
    reading = Huayu::MetroMap.reading(station)
    {
      text: station.printed,
      zhuyin: reading["zhuyin"],
      pinyin: reading["pinyin"],
      meaning: (helpers.shown_gloss(word.page_meaning, word) if word),
      official: station.official,
      lines: lines_for(station),
      abbr: word&.page_value("abbr")&.dig("text"),
      abbrReading: word&.page_value("abbr")&.dig("zhuyin") || word&.page_value("abbr")&.dig("pinyin"),
      href: (dict_entry_path(text: word.text) if word)
    }.compact
  end

  def lines_for(station)
    here = Huayu::MetroMap.lines_at(station).map { |line, id| "#{line.name} #{Huayu::MetroMap.code(id)}" }
    nearby = Huayu::MetroMap.transfers_from(station).map do |line, id|
      "#{line.name} #{Huayu::MetroMap.code(id)} #{Huayu::MetroMap.station(id).name}"
    end

    here + nearby
  end
end
