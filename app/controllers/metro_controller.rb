# frozen_string_literal: true

class MetroController < ApplicationController
  include DeferredParts
  include SharedMarkup

  allow_unauthenticated_access
  publicly_cacheable
  deferred_parts :part
  helper_method :city_map

  before_action :load_cities

  def show
  end

  def part
    render_part("metro-#{@city.key}", city_map(@city))
  end

  private

  def load_cities
    @cities = Huayu::MetroMap.cities
    @city = @cities.find { |city| city.key == params[:city] }
    raise ActiveRecord::RecordNotFound if params[:city] && @city.nil?
  end

  def city_map(city)
    shared_partial("metro/city", city.key, Lexeme.visibility_key(current_user)) { {city:, cards: cards_for(city)} }
  end

  def cards_for(city)
    @words = Lexeme
      .where(kind: Lexeme::DICTIONARY_KINDS, text: city.stations.filter_map(&:word))
      .visible_to(current_user)
      .index_by(&:text)
    city.stations.to_h { |station| [station.key, card_for(station)] }
  end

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
