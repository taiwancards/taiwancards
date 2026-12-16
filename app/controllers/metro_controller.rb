# frozen_string_literal: true

class MetroController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable
  LINES = [
    ["文湖線", "#c48c31"],
    ["淡水信義線", "#d8232a"],
    ["松山新店線", "#128b45"],
    ["中和新蘆線", "#f5a623"],
    ["板南線", "#0a59ae"],
    ["環狀線", "#ffdb00"],
    ["淡海輕軌", "#8a2be2"],
    ["安坑輕軌", "#00a0a0"],
    ["三鶯線", "#50bad4"]
  ].freeze

  BRANCHES = {
    "淡水信義線" => ["北投", %w[新北投]],
    "松山新店線" => ["七張", %w[小碧潭]],
    "中和新蘆線" => ["大橋頭", %w[三重國小 三和國中 徐匯中學 三民高中 蘆洲]],
    "淡海輕軌" => ["濱海沙崙", %w[臺北海洋大學 沙崙 淡水漁人碼頭]]
  }.freeze

  WIDTH = 900
  HEIGHT = 900
  PAD = 46

  def show
    @collection = Collection.curated.find_by(kind: :everyday)
    @lines = LINES
    @stations = ordered_stations
    @placed = @stations.values.flatten.uniq.select { |lexeme| lexeme.data["lat"].present? }
    @points = project(@placed)
    @cards = @placed.index_by(&:text).transform_values { |lexeme| card_for(lexeme) }
    @segments = @stations.to_h { |name, stations| [name, segments_for(name, stations)] }
  end

  def segments_for(name, stations)
    junction, branch = BRANCHES.fetch(name, [nil, []])
    [stations.map(&:text) - branch, [junction, *branch]]
      .map { |run| run.filter_map { |text| @points[text] } }
      .select { |run| run.size > 1 }
  end

  def project(stations)
    return {} if stations.empty?

    lats = stations.map { |lexeme| lexeme.data["lat"].to_f }
    lons = stations.map { |lexeme| lexeme.data["lon"].to_f }
    lat_span = [lats.max - lats.min, 0.0001].max
    lon_span = [lons.max - lons.min, 0.0001].max
    scale = [(WIDTH - (PAD * 2)) / lon_span, (HEIGHT - (PAD * 2)) / lat_span].min

    stations.to_h { |lexeme|
      x = PAD + ((lexeme.data["lon"].to_f - lons.min) * scale)
      y = HEIGHT - PAD - ((lexeme.data["lat"].to_f - lats.min) * scale)
      [lexeme.text, [x.round(1), y.round(1)]]
    }
  end

  private

  def ordered_stations
    return {} if @collection.nil?

    scope = @collection
      .lexemes
      .where("lexemes.data -> 'lines' IS NOT NULL")
      .order(Arel.sql("collection_items.position"))
      .to_a

    LINES.to_h { |name, _|
      on_line = scope.select { |lexeme| lexeme.data["lines"].is_a?(Hash) && lexeme.data["lines"].key?(name) }
      [name, on_line.sort_by { |lexeme| lexeme.data["lines"][name].to_i }]
    }
  end

  def line_names(lexeme)
    lines = lexeme.data["lines"]
    names = lines.is_a?(Hash) ? lines.keys : Array(lines)
    order = LINES.map(&:first)
    names.sort_by { |name| order.index(name) || order.size }
  end

  def card_for(lexeme)
    {
      text: lexeme.text,
      zhuyin: lexeme.page_readings["zhuyin"],
      pinyin: lexeme.spelled_pinyin(lexeme.page_readings),
      meaning: lexeme.page_meaning(I18n.locale),
      lines: line_names(lexeme),
      abbr: lexeme.page_value("abbr")&.dig("text"),
      abbrReading: lexeme.page_value("abbr")&.dig("zhuyin") || lexeme.page_value("abbr")&.dig("pinyin"),
      href: dict_entry_path(lexeme.text)
    }
  end
end
