# frozen_string_literal: true

module PlacesHelper
  def place_tokens(tokens, &)
    spans = (@place_spans && @place_spans[tokens]) || []
    return mandarin_tokens(tokens, &) if spans.empty?

    mandarin_line(
      spans.each_with_index.flat_map { |span, at|
        from = at.zero? ? 0 : spans[at - 1].last + 1
        [*place_free_units(tokens[from...span.first], &), place_unit(span, tokens, &)]
      } +
        place_free_units(tokens[(spans.last.last + 1)..], &)
    )
  end

  def place_payload(text, places)
    {text:, **place_reading(text, places), line: place_line(places), href: dict_entry_path(text:)}.compact
  end

  def place_reading(text, places)
    readings = places.map { |place| [place.zhuyin, place.pinyin] }.uniq
    zhuyin, pinyin = readings.first if readings.one?
    {zhuyin: zhuyin.presence, pinyin: Huayu::PinyinSpelling.call(text, pinyin).presence}
  end

  def place_line(places)
    count = places.map(&:locality).uniq.size
    return place_namesakes(places, count) if count > 1

    place = places.find { |candidate| candidate.kind != "settlement" } || places.first
    kind = place_kind(place)
    return kind if place.county.nil?

    return place_in_county(kind, place.county) if place.township.nil?

    county = Huayu::PlaceNames.label(place.county)
    town = Huayu::PlaceNames.label(place.township)
    t(Huayu::PlaceNames.side?(place.township) ? "places.in_side" : "places.in_town", kind:, town:, county:)
  end

  Region = Data.define(:line, :place, :towns)

  def place_regions(places)
    located = places.select(&:county)
    return [Region.new(line: place_kind(places.first), place: nil, towns: [])] if located.empty?

    located
      .group_by { |place| [place_kind(place), place.county] }
      .sort_by { |(_kind, county), rows| [-rows.size, county] }
      .map do |(kind, county), rows|
        towns = rows.select(&:township).uniq(&:township)
        next Region.new(line: place_line(rows), place: rows.find(&:latitude), towns: []) if towns.size < 2

        Region.new(line: place_in_county(kind, county), place: nil, towns:)
      end
  end

  def place_on_map(label, place)
    return label if place&.latitude.nil?

    link_to(label, map_link_path(place), class: "underline-offset-4 hover:underline", target: "_blank", rel: "noopener")
  end

  private

  def place_in_county(kind, county)
    t(county.end_with?("縣") ? "places.in_county" : "places.in_city", kind:, county: Huayu::PlaceNames.label(county))
  end

  def place_free_units(tokens, &) = tokens.flat_map { |token| mandarin_token_units(token, &) }

  def place_unit(span, tokens, &)
    content = tag.span(
      mandarin_tokens(tokens[span.first..span.last], &),
      class: "place-name",
      data: {place: place_payload(span.text, span.places).to_json, action: "click->analyzer#openPlace"}
    )
    mandarin_word(span.text, content)
  end

  def place_kind(place) = t("places.kinds.#{place.ward? ? "ward" : place.kind}")

  def place_namesakes(places, count)
    kinds = places.map { |place| place_kind(place) }.uniq
    kinds.one? ? t("places.namesakes_of_kind", kind: kinds.first, count:) : t("places.namesakes", count:)
  end
end
