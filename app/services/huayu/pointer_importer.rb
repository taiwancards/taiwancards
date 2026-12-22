# frozen_string_literal: true

module Huayu
  class PointerImporter
    FULL_KINDS = %i[word collocation].freeze

    def initialize(store: WordPointerStore, io: $stdout)
      @store = store
      @io = io
    end

    def call
      entries = @store.read
      texts = entries.map(&:text)
      rejected = texts.select { |text| WordRejectStore.texts.include?(text) }
      raise ArgumentError, "listed both as pointer and as rejected: #{rejected.join(" ")}" if rejected.any?

      replaced = destroy(Lexeme.where(kind: FULL_KINDS, text: texts))
      dropped = destroy(Lexeme.pointer.where.not(text: texts))
      written = entries.count { |entry| write(entry) }
      TextAnalyzer.reset_vocabulary! if replaced.positive?

      @io.puts(
        format(
          "pointer entries %d, written %d, full rows replaced %d, dropped %d",
          texts.size,
          written,
          replaced,
          dropped
        )
      )
      {listed: texts.size, written:, replaced:, dropped:}
    end

    private

    def china?(text) = ChinaGuard.instance.markers.include?(text) || nil

    def destroy(scope) = scope.ids.each_slice(200).sum { |slice| Lexeme.where(id: slice).destroy_all.size }

    def write(entry)
      lexeme = Lexeme.find_or_initialize_by(kind: :pointer, text: entry.text)
      lexeme.assign_attributes(
        readings: {"zhuyin" => entry.zhuyin, "pinyin" => entry.pinyin},
        meanings: {},
        data: {"equivalents" => entry.equivalents, "share" => entry.share, "china" => china?(entry.text)}.compact
      )
      return false unless lexeme.changed?

      lexeme.save!
    end
  end
end
