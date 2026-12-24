# frozen_string_literal: true

require "open3"

module Fonts
  class Toolbox
    SCRIPT = Rails.root.join("app/services/fonts/font_tools.py")
    PACKAGES = %w[fonttools brotli].freeze

    def initialize(workspace)
      @venv = workspace.join("venv")
    end

    def prepare
      run("python3", "-m", "venv", @venv)
      run(@venv.join("bin/pip"), "install", "-q", *PACKAGES)
    end

    def coverage(source) = JSON.parse(tool("coverage", source))

    def rename(source, target, name) = tool("rename", source, target, name)

    def outline(source, fallback, target, rows) = tool("outline", source, fallback, target, rows.to_json)

    def subset(source, points, target, hinting: true)
      run(
        @venv.join("bin/pyftsubset"),
        source,
        "--unicodes=#{points.map { |point| format("U+%04X", point) }.join(",")}",
        "--flavor=woff2",
        "--layout-features=*",
        "--name-IDs=*",
        hinting ? "--hinting" : "--no-hinting",
        "--output-file=#{target}"
      )
    end

    private

    def tool(*) = run(@venv.join("bin/python"), "-I", SCRIPT, *)

    def run(*command)
      output, errors, status = Open3.capture3(*command.map(&:to_s))
      raise "#{command.first(3).join(" ")} failed: #{errors.lines.last(3).join.strip}" unless status.success?

      output
    end
  end
end
