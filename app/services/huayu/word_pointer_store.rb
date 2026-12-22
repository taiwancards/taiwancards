# frozen_string_literal: true

module Huayu
  class WordPointerStore < JsonlStore
    PATH = AppData.path("huayu/word_pointers.jsonl")

    Entry = Data.define(:text, :zhuyin, :pinyin, :equivalents, :share)

    class << self
      def texts = read.map(&:text).to_set
    end
  end
end
