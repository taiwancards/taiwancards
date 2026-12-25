# frozen_string_literal: true

module Fonts
  class Slicer
    ZHUYIN = "U+02C7,U+02CA,U+02CB,U+02D9,U+3105-312F,U+31A0-31BF"
    RANGES = "U+0020-007E,U+00A0-00FF,U+2000-206F,U+3000-303F,U+FF00-FFEF"
    UI_GLYPHS = "U+81FA"
    CORE_SIZE = 300
    SLICE_SIZE = 1200
    UNRANKED = [Float::INFINITY, Float::INFINITY].freeze

    FORMATS = {".woff2" => "woff2", ".ttf" => "truetype", ".otf" => "opentype"}.freeze

    def initialize(toolbox, hinting: true, zhuyin: true, slice_size: SLICE_SIZE, leading: [])
      @toolbox = toolbox
      @hinting = hinting
      @zhuyin = zhuyin
      @slice_size = slice_size
      @leading = leading
    end

    def plan
      pinned = expand("#{RANGES},#{ZHUYIN},#{UI_GLYPHS}")
      characters = ordered_characters
      core = (pinned + characters.first(CORE_SIZE).map(&:ord)).uniq.sort
      rest = characters.drop(CORE_SIZE).map(&:ord).uniq - core
      [core, rest.each_slice(@slice_size).map(&:sort)]
    end

    def slice(source:, plan:, prefix:, directory:)
      covered = @toolbox.coverage(source).to_set
      covered -= expand(ZHUYIN) unless @zhuyin
      core, slices = plan
      parts = [["#{prefix}-core", core]]
      digits = [2, slices.size.digits.size].max
      slices.each.with_index(1) { |points, index| parts << ["#{prefix}-#{index.to_s.rjust(digits, "0")}", points] }

      parts.filter_map do |name, points|
        present = points.select { |point| covered.include?(point) }
        [build(source, present, name, directory), present] if present.any?
      end
    end

    def face(family:, weight:, source:, points:)
      <<~CSS
        @font-face {
          font-family: '#{family}';
          font-style: normal;
          font-weight: #{weight};
          font-display: swap;
          src: url("#{source}") format('#{FORMATS.fetch(File.extname(source))}');#{range_line(points)}
        }
      CSS
    end

    private

    def ordered_characters
      ranks = @leading.empty? ? rank_map : {}
      places = @leading.each_with_index.to_h
      rendered_text
        .flat_map(&:chars)
        .uniq
        .select { |char| han?(char) }
        .sort_by { |char| [places.fetch(char, Float::INFINITY), *ranks.fetch(char, UNRANKED), char.ord] }
    end

    def rendered_text
      Lexeme.pluck(:text) + Lexeme.pluck(:data).map(&:to_s)
    end

    def han?(char)
      point = char.ord

      point.between?(0x2E80, 0x2EF3) ||
        point.between?(0x2F00, 0x2FDF) ||
        point.between?(0x2FF0, 0x2FFB) ||
        point.between?(0x3400, 0x4DBF) ||
        point.between?(0x4E00, 0x9FFF) ||
        point.between?(0xF900, 0xFAFF)
    end

    def rank_map
      Lexeme
        .pluck(:text, Arel.sql("(data->>'freq_rank')::int"), Arel.sql("(data->>'moe_index')::int"))
        .each_with_object({}) do |(text, frequency, dictionary), map|
          next unless text.chars.size == 1

          candidate = [frequency || Float::INFINITY, dictionary || Float::INFINITY]
          current = map[text]
          map[text] = candidate if current.nil? || (candidate <=> current).negative?
        end
    end

    def expand(ranges)
      ranges.split(",").flat_map { |token|
        bounds = token.strip.delete_prefix("U+").split("-").map { |value| value.to_i(16) }
        bounds.size == 1 ? bounds : (bounds.first..bounds.last).to_a
      }
    end

    def build(source, points, name, directory)
      scratch = directory.join("#{name}.woff2")
      @toolbox.subset(source, points, scratch, hinting: @hinting)
      target = directory.join("#{name}-#{Digest::SHA256.file(scratch).hexdigest[0, 8]}.woff2")
      FileUtils.mv(scratch, target)
      target
    end

    def range_line(points)
      points && "\n  unicode-range: #{unicode_range(points)};"
    end

    def unicode_range(points)
      points
        .slice_when { |previous, current| current != previous + 1 }
        .map { |run|
          run.size == 1 ? format("U+%04X", run.first) : format("U+%04X-%04X", run.first, run.last)
        }
        .join(", ")
    end
  end
end
