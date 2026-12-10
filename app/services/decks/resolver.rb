# frozen_string_literal: true

module Decks
  class Resolver
    class << self
      def ids_for(entry, index)
        Array(entry["items"]).filter_map { |kind, text| index[[kind.to_s, text]] }.uniq
      end
    end

    def initialize(user)
      @user = user
    end

    def call(entries)
      by_kind = Hash.new { |hash, key| hash[key] = [] }
      Array(entries).each do |entry|
        Array(entry["items"]).each do |kind, text|
          by_kind[kind.to_s] << text if Lexeme.kinds.key?(kind.to_s)
        end
      end

      by_kind.each_with_object({}) do |(kind, texts), index|
        kinds = Lexemes::Removal::TWINS.include?(kind) ? [kind, *(Lexemes::Removal::TWINS - [kind])] : [kind]
        Lexeme
          .visible_to(@user)
          .where(kind: kinds, text: texts.uniq)
          .in_order_of(:kind, kinds)
          .pluck(:text, :id)
          .each { |text, id| index[[kind, text]] ||= id }
      end
    end
  end
end
