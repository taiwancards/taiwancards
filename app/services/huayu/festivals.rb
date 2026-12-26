# frozen_string_literal: true

module Huayu
  class Festivals
    DATA = JsonData.new("huayu/festivals.json", default: [])
    LONGEST_MONTH = 30

    Span = Data.define(:from, :to, :exact) do
      def exact? = exact
    end

    Festival = Data.define(
      :slug,
      :text,
      :zhuyin,
      :pinyin,
      :names,
      :county,
      :township,
      :venue,
      :latitude,
      :longitude,
      :rule,
      :summaries,
      :words,
      :movable
    ) do
      def name(locale = I18n.locale) = Locales.pick(names, locale)

      def summary(locale = I18n.locale) = Locales.pick(summaries, locale)

      def announced? = rule["type"] == "announced"

      def next_span(today)
        ((today.year - 1)..Festivals.last_year).each do |year|
          next unless held?(year)

          span = span_in(year)
          return span if span && span.to >= today
        end

        nil
      end

      private

      def held?(year)
        return LunarCalendar.years[year]&.leap_month.to_i.positive? if rule["years"] == "leap_lunar_year"

        interval = rule["interval"].to_i
        interval < 2 || ((year - rule["base_year"]) % interval).zero?
      end

      def span_in(year)
        return usual_span(year) if announced?
        return term_span(year) if rule["type"] == "solar_term"

        from = moment(rule, year, calendar)
        return if from.nil?

        to = rule["end"] ? closing(rule, year, calendar) : from
        Span.new(from:, to: to || from, exact: true)
      end

      def usual_span(year)
        usual = rule["usual"]
        system = usual["calendar"]
        from = moment({"day" => 1}.merge(usual), year, system)
        ending = usual["end"] || usual.slice("month")
        to = usual["day"] && usual["end"].nil? ? from : closing({**usual, "end" => ending}, year, system)
        Span.new(from:, to: to || from, exact: false) if from
      end

      def term_span(year)
        date = SolarTerms.date_for(rule["term"], year)
        Span.new(from: date + rule["offset"].to_i, to: date + rule["offset"].to_i, exact: true) if date
      end

      def calendar = rule["calendar"] || rule["type"]

      def closing(part, year, system)
        ending = part["end"]
        later = ending["month"] < part["month"] ? year + 1 : year
        (moment(ending, later, system) if ending["day"]) || last_day(ending["month"], later, system)
      end

      def last_day(month, year, system)
        return Date.new(year, month, -1) if system == "gregorian"

        LONGEST_MONTH.downto(LONGEST_MONTH - 1).each do |day|
          date = LunarCalendar.to_gregorian(year, month, day)
          return date if date
        end

        nil
      end

      def moment(part, year, system)
        date = if system == "gregorian"
          Date.new(year, part["month"], part["day"])
        else
          LunarCalendar.to_gregorian(
            year,
            part["month"],
            part["day"]
          )
        end
        return if date.nil?

        date += part["offset"].to_i
        part["weekday"] ? date + ((Date::DAYNAMES.index(part["weekday"].capitalize) - date.wday) % 7) : date
      end
    end

    class << self
      def all
        DATA.value.map do |row|
          Festival.new(
            slug: row["slug"],
            text: row["name"],
            zhuyin: row["zhuyin"],
            pinyin: row["pinyin"],
            names: row["names"],
            county: row["county"],
            township: row["township"],
            venue: row["venue"],
            latitude: row["lat"],
            longitude: row["lon"],
            rule: row["rule"],
            summaries: row["summary"],
            words: row["words"],
            movable: row["movable"]
          )
        end
      end

      def upcoming(today)
        all
          .map { |festival| [festival, festival.next_span(today)] }
          .select(&:last)
          .sort_by { |festival, span| [[span.from, today].max, span.to, festival.slug] }
      end

      def last_year = LunarCalendar.last_year - 1
    end
  end
end
