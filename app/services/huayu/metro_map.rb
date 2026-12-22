# frozen_string_literal: true

module Huayu
  class MetroMap
    DATA = JsonData.new("huayu/metro.json", default: {"cities" => [], "transfers" => [], "stations" => []})
    KILOMETERS_PER_DEGREE = 111.0
    SIDE = 70
    EDGE = 30

    Station = Data.define(:ids, :name, :pinyin, :second, :en, :ja, :word, :lat, :lon) do
      def key = ids.first

      def codes = ids.map { |id| MetroMap.code(id) }

      def printed = second ? "#{name}(#{second["name"]})" : name

      def official(locale = I18n.locale) = locale.to_s == "ja" ? ja : en

      def reading
        parts = [spoken(name, pinyin), second && spoken(second["name"], second["pinyin"])].compact
        %w[zhuyin pinyin].to_h { |kind|
          [kind, parts.map { |part| part[kind] }.then { |main, aka| aka ? "#{main} (#{aka})" : main }]
        }
      end

      private

      def spoken(text, pinyin)
        zhuyin = pinyin.split(" / ").map { |part| Zhuyin.from_pinyin(part) }.join(" / ")
        reading = SpokenTones.call(text, {"pinyin" => pinyin, "zhuyin" => zhuyin})
        reading.merge("pinyin" => PinyinSpelling.call(text, reading["pinyin"]))
      end
    end

    Line = Data.define(:name, :kind, :color, :system, :runs) do
      def ids = runs.flatten.uniq
    end

    class City
      attr_reader :key, :hub, :lines, :stations

      def initialize(row, stations)
        @key = row["key"]
        @scale = row["scale"]
        @lines = row["lines"].map do |line|
          runs = line["runs"].map { |run| run.map { |code| "#{line["system"]}-#{code}" } }
          Line.new(name: line["name"], kind: line["kind"], color: line["color"], system: line["system"], runs:)
        end

        @hub = stations.fetch(row["hub"])
        @stations = @lines.flat_map(&:ids).map { |id| stations.fetch(id) }.uniq
      end

      def width = (bounds[:width] + (SIDE * 2)).ceil

      def height = (bounds[:height] + (EDGE * 2)).ceil

      def points = @points ||= stations.to_h { |station| [station.key, place(station)] }

      def labels
        @labels ||= MetroLabels
          .new(points:, names: stations.to_h { |station| [station.key, station.name] }, tracks:, width:, height:)
          .call
      end

      def path(run) = run.map { |id| points.fetch(MetroMap.station(id).key) }

      private

      def tracks = lines.flat_map { |line| line.runs.flat_map { |run| path(run).each_cons(2).to_a } }

      def bounds
        @bounds ||= begin
          south, north = stations.map(&:lat).minmax
          west, east = stations.map(&:lon).minmax
          upright = KILOMETERS_PER_DEGREE * @scale
          across = upright * Math.cos((south + north) / 2 * Math::PI / 180)
          {north:, west:, upright:, across:, width: (east - west) * across, height: (north - south) * upright}
        end
      end

      def place(station)
        x = SIDE + ((station.lon - bounds[:west]) * bounds[:across])
        y = EDGE + ((bounds[:north] - station.lat) * bounds[:upright])
        [x.round(1), y.round(1)]
      end
    end

    class << self
      def cities = @cities ||= DATA.value["cities"].map { |row| City.new(row, stations) }

      def station(id) = stations.fetch(id)

      def code(id) = id.split("-", 2).last

      def reading(station) = (@readings ||= {})[station.key] ||= station.reading

      def lines_at(station)
        station.ids.map { |id| [line_of(id), id] }
      end

      def transfers_from(station)
        DATA.value["transfers"]
          .filter_map { |pair| (pair - station.ids).first if pair.intersect?(station.ids) }
          .map { |id| [line_of(id), id] }
      end

      def reset!
        DATA.reset!
        @cities = @stations = @line_of = @readings = nil
      end

      private

      def line_of(id)
        @line_of ||= cities.flat_map(&:lines).flat_map { |line| line.ids.map { |code| [code, line] } }.to_h
        @line_of.fetch(id)
      end

      def stations
        @stations ||= DATA.value["stations"].each_with_object({}) do |row, index|
          station = Station.new(**Station.members.to_h { |member| [member, row[member.to_s]] })
          station.ids.each { |id| index[id] = station }
        end
      end
    end
  end
end
