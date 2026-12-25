# frozen_string_literal: true

class FestivalsController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable ttl: 1.hour, stale: 1.hour

  def index
    @today = Date.current
    upcoming = Huayu::Festivals.upcoming(@today)
    @counties = upcoming.map { |festival, _span| festival.county }.tally.sort_by { |county, count| [-count, county] }
    @county = params[:county].presence_in(@counties.map(&:first))
    @festivals = @county ? upcoming.select { |festival, _span| festival.county == @county } : upcoming
    @months = @festivals.group_by { |_festival, span| [span.from, @today].max.beginning_of_month }
    @words = Lexeme
      .where(kind: Lexeme::DICTIONARY_KINDS, text: @festivals.flat_map { |festival, _span| festival.words })
      .visible_to(current_user)
      .in_order_of(:kind, Lexeme::DICTIONARY_KINDS)
      .to_a
      .uniq(&:text)
      .index_by(&:text)
  end
end
