# frozen_string_literal: true

require "json"
require "open3"

module Deploy
  class DataEdits
    QUOTED = /"(?:[^"\\]|\\.)*"/
    CELL = /["\t,|]/
    ITEM = %r{<li>(.*?)</li>}
    MARKUP = /<[^>]*>/
    DASH = /\s*[—–]\s+/

    def initialize(root: AppData.path("."))
      @root = root.to_s
    end

    def revision = git("rev-parse", "HEAD")&.strip.presence

    def since(revision)
      return nil if revision.blank?

      diff = git("diff", "--no-color", "--no-ext-diff", "--no-textconv", "--unified=0", revision)
      diff && Edits.new(diff)
    end

    class Edits
      def self.key(value) = value.to_s.downcase.gsub(/[^\p{L}\p{M}\p{N}]+/, "")

      def initialize(diff)
        @known = Set.new
        diff.each_line do |line|
          next unless line.start_with?("+", "-") && !line.start_with?("+++ ", "--- ")

          remember(line[1..].chomp)
        end
      end

      def cover?(*values) = values.flatten.any? { |value| @known.include?(self.class.key(value)) }

      private

      def remember(line)
        line.split(CELL).each { |cell| add(cell) }
        line.scan(QUOTED) { |quoted| add(unquote(quoted)) }
        line.scan(ITEM) { |(item)| item.gsub(MARKUP, "").split(DASH).each { |part| add(part) } }
      end

      def add(value)
        key = self.class.key(value)
        @known << key unless key.empty?
      end

      def unquote(quoted)
        JSON.parse(quoted)
      rescue JSON::ParserError
        quoted
      end
    end

    private

    def git(*)
      output, status = Open3.capture2("git", "-C", @root, *, err: File::NULL)
      output.force_encoding(Encoding::UTF_8).scrub if status.success?
    end
  end
end
