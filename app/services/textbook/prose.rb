# frozen_string_literal: true

module Textbook
  module Prose
    QUOTED = /\{([^{}]+)\}/

    module_function

    def pieces(text)
      text.to_s.split(QUOTED).each_with_index.filter_map do |part, index|
        [part, index.odd?] unless part.empty?
      end
    end

    def mandarin(text) = text.to_s.scan(QUOTED).flatten
  end
end
