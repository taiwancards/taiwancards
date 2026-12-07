# frozen_string_literal: true

require "json"
require "digest"

module Pronunciation
  module Corpus
    class SpeakerSplit
      FILE = "test_split.json"

      def initialize(store: TemplateStore.instance, io: $stdout)
        @store = store
        @io = io
      end

      def write!
        donors, held = call
        path = File.join(@store.root, FILE)
        payload = File.exist?(path) ? JSON.parse(File.read(path)) : {}
        payload[Tokens::HELD_OUT] = held
        payload["held_out_note"] = "voices no template is built from, so the report can measure a stranger"
        payload[Tokens::DONORS] = donors
        payload["donor_note"] = "voices that only fill context cells the studio voices cannot, never scored"
        File.write(path, JSON.pretty_generate(payload))
        Tokens.reset!
        @io&.puts("  held out #{held.length} Common Voice speakers, #{donors.length} lend tokens")
        path
      end

      def call = voices.partition { |speaker| self.class.donor?(speaker) }

      def self.donor?(speaker) = Digest::SHA256.hexdigest(speaker.to_s)[0, 8].to_i(16).even?

      private

      def voices
        @voices ||= read_voices
      end

      def read_voices
        path = File.join(@store.root, CommonVoiceTokens::DIR, CommonVoiceTokens::FILE)
        return [] unless File.exist?(path)

        JSON
          .parse(File.read(path))["tokens"]
          .values
          .flatten(1)
          .map { |token| token["speaker"] }
          .uniq
          .sort
      end
    end
  end
end
