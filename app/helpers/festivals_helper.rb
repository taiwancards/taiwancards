# frozen_string_literal: true

module FestivalsHelper
  def festival_when(span)
    text = [span.from, span.to].uniq.map { |date| festival_day(date) }.join(" – ")
    span.exact? ? text : t("festivals.usually", span: text)
  end

  def festival_month(month)
    t("festivals.month", month: t("festivals.months")[month.month - 1], year: month.year)
  end

  def festival_note(festival)
    t("festivals.announced") if festival.announced? || festival.movable
  end

  def festival_map_path(festival)
    return map_path(anchor: "map=16/#{festival.latitude}/#{festival.longitude}") if festival.latitude

    county = festival.county
    township = festival.township
    return map_path(q: county, kind: "county", county:) if township.nil?

    map_path(q: township, kind: "township", county:, township:)
  end

  def festival_place(festival)
    [festival.township, festival.county].compact.map { |area| Huayu::PlaceNames.label(area) }.join(", ")
  end

  private

  def festival_day(date) = l(date, format: :long)
end
