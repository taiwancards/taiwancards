# frozen_string_literal: true

module Huayu
  class PlacePopulation
    DATA = JsonData.new("huayu/place_population.json", default: {"month" => nil, "rows" => {}})

    Entry = Data.define(:people, :households, :month)

    class << self
      def for(place)
        people, households = DATA.value["rows"][key(place)]
        Entry.new(people:, households:, month:) if people
      end

      def month = DATA.value["month"]&.then { |text| Date.strptime(text, "%Y-%m") }

      private

      def key(place)
        case place.kind
        when "county"
          "#{place.text}||"
        when "township"
          "#{place.county}|#{place.text}|"
        when "village"
          "#{place.county}|#{place.township}|#{place.text}"
        end
      end
    end
  end
end
