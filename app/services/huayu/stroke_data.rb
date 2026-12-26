# frozen_string_literal: true

module Huayu
  class StrokeData
    PATH = AppData.path(StrokeBuild::TARGET)
    ATTRIBUTION = "教育部 國字標準字體筆順學習網"
    SOURCE_URL = "https://stroke-order.learningweb.moe.edu.tw/"

    class << self
      def raw(char)
        offset, length = index[char]
        return nil if offset.nil?

        File.read(PATH, length, offset).force_encoding(Encoding::UTF_8)
      end

      def count(char)
        line = raw(char)
        line && JSON.parse(line).fetch("strokes").size
      end

      def available?
        PATH.exist?
      end

      def has?(char)
        index.key?(char)
      end

      def size = index.size

      def version
        @version ||= PATH.exist? ? Digest::SHA256.file(PATH).hexdigest.first(8) : "0"
      end

      def reset!
        @index = nil
        @version = nil
      end

      private

      def index
        @index ||= build_index
      end

      def build_index
        return {} unless PATH.exist?

        map = {}
        offset = 0
        File.open(PATH, "rb") do |file|
          file.each_line do |line|
            match = line.match(/\A\{"character":"(.+?)"/)
            map[match[1].force_encoding("UTF-8")] = [offset, line.bytesize] if match
            offset += line.bytesize
          end
        end

        map
      end
    end
  end
end
