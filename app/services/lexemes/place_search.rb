# frozen_string_literal: true

module Lexemes
  class PlaceSearch
    LIMIT = 10
    SHAPE = /\A\p{Han}{2,20}\z/

    Result = Data.define(:text, :places)

    def call(query, limit: LIMIT)
      text = query.to_s.strip
      return [] unless text.match?(SHAPE)

      names = names_for([text, *Huayu::VariantForms.tai_twins(text)], limit)
      return [] if names.empty?

      places = searchable.where(text: names).order(:id).group_by(&:text)
      names.map { |name| Result.new(text: name, places: places.fetch(name)) }
    end

    def named(text)
      return [] unless text.to_s.match?(SHAPE)

      searchable.where(text: [text, *Huayu::VariantForms.tai_twins(text)]).order(:id).to_a
    end

    private

    def names_for(spellings, limit)
      searchable
        .named_like(spellings)
        .group(:text)
        .order(Arel.sql("char_length(places.text), count(*) DESC, places.text"))
        .limit(limit)
        .pluck(:text)
    end

    def searchable = Place.where.not(kind: Place::AREAS)
  end
end
