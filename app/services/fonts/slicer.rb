# frozen_string_literal: true

module Fonts
  class Slicer
    RANGES = "U+0020-007E,U+00A0-00FF,U+2000-206F,U+3000-303F,U+FF00-FFEF," \
      "U+3105-312F,U+31A0-31BF,U+02C7,U+02CA,U+02CB,U+02D9"
    UI_GLYPHS = "U+81FA"
    CORE_SIZE = 300
    SLICE_SIZE = 1200

    def initialize(workspace)
      @workspace = workspace
    end

    def prepare_python
      venv = @workspace.join("venv")
      return nil unless system("python3", "-m", "venv", venv.to_s, out: File::NULL, err: File::NULL)

      pip = venv.join("bin/pip")
      return nil unless system(pip.to_s, "install", "-q", "fonttools", "brotli", out: File::NULL, err: File::NULL)

      venv.join("bin/pyftsubset")
    end

    def plan
      pinned = expand("#{RANGES},#{UI_GLYPHS}")
      characters = ordered_characters
      core = (pinned + characters.first(CORE_SIZE).map(&:ord)).uniq.sort
      rest = characters.drop(CORE_SIZE).map(&:ord).uniq - core
      [core, rest.each_slice(SLICE_SIZE).map(&:sort)]
    end

    def slice(python:, ttf:, plan:, prefix:, directory:)
      core, slices = plan
      faces = [[build(python, ttf, core, "#{prefix}-core", directory), core]]
      slices.each_with_index do |points, index|
        faces << [build(python, ttf, points, format("%s-%02d", prefix, index + 1), directory), points]
      end

      faces
    end

    def mark(python:, ttf:, character:)
      target = @workspace.join("mark-#{character.ord.to_s(16)}.woff2")
      raise "pyftsubset failed for the #{character} mark" unless subset(python, ttf, [character.ord], target)

      "data:font/woff2;base64,#{Base64.strict_encode64(target.binread)}"
    end

    def face(family:, weight:, source:, points:)
      <<~CSS
        @font-face {
          font-family: '#{family}';
          font-style: normal;
          font-weight: #{weight};
          font-display: swap;
          src: url("#{source}") format('woff2');
          unicode-range: #{unicode_range(points)};
        }
      CSS
    end

    private

    def ordered_characters
      ranks = rank_map
      rendered_text
        .flat_map(&:chars)
        .uniq
        .select { |char| han?(char) }
        .sort_by { |char| ranks.fetch(char, [Float::INFINITY, Float::INFINITY]) + [char.ord] }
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

    def build(python, ttf, points, prefix, directory)
      scratch = @workspace.join("#{prefix}.woff2")
      raise "pyftsubset failed for #{prefix}" unless subset(python, ttf, points, scratch)

      name = "#{prefix}-#{Digest::SHA256.file(scratch).hexdigest[0, 8]}.woff2"
      FileUtils.mv(scratch, directory.join(name))
      name
    end

    def subset(python, ttf, points, target)
      system(
        python.to_s,
        ttf.to_s,
        "--unicodes=#{points.map { |point| format("U+%04X", point) }.join(",")}",
        "--flavor=woff2",
        "--layout-features=*",
        "--name-IDs=*",
        "--output-file=#{target}",
        out: File::NULL,
        err: File::NULL
      )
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
