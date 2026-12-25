# frozen_string_literal: true

module MapHelper
  GROUPS = %w[nature culture transit food shop service].freeze

  def map_result(place)
    {
      text: place.text,
      kind: place.kind,
      county: place.county,
      township: place.township,
      lat: place.latitude,
      lng: place.longitude,
      box: (Huayu::TaiwanMap.area(place.county, (place.text if place.kind == "township")) if area?(place)),
      line: place_line([place]),
      **place_reading(place.text, [place])
    }.compact
  end

  def map_settings
    {
      **map_sources,
      card: map_card_path,
      search: map_search_path,
      groups: GROUPS,
      names: Huayu::TaiwanMap.area_names,
      labels: t("map.controls")
    }
  end

  def map_sources
    {
      base: Huayu::TaiwanMap.base_url,
      around: Huayu::TaiwanMap.around_url,
      places: Huayu::TaiwanMap.places_url,
      glyphs: Huayu::TaiwanMap.glyphs_url,
      sprite: Huayu::TaiwanMap.sprite_url,
      worker: asset_path("maplibre-gl-worker.js"),
      reading: {"zhuyin" => "z", "pinyin" => "p"}[readings_mode]
    }.compact
  end

  def map_link_path(place)
    map_path(q: place.text, kind: place.kind, county: place.county, township: place.township)
  end

  def map_kind_line(place, kind, county, township)
    kind = place.ward? ? "ward" : place.kind if place
    label = t("places.kinds")[kind.to_s.to_sym] unless Place::AREAS.include?(kind)
    [label, *[township, county].compact.uniq.map { |area| Huayu::PlaceNames.label(area) }].compact_blank.join(" · ")
  end

  private

  def area?(place) = Place::AREAS.include?(place.kind)
end
