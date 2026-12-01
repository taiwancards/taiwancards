# frozen_string_literal: true

module Huayu
  class StrokeConversion
    SCALE = 1024 / 2048.0
    BASELINE = 900
    STEP = 64

    def call(character, strokes)
      converted = strokes.map { |stroke| [path(stroke.fetch("outline")), track(stroke.fetch("track"))] }
      {"character" => character, "strokes" => converted.map(&:first), "medians" => converted.map(&:last)}
    end

    private

    def path(outline)
      segments = outline.each_with_index.map do |command, index|
        segment = segment(command)
        command.fetch("type") == "M" && index.positive? ? "Z #{segment}" : segment
      end

      "#{segments.join(" ")} Z"
    end

    def segment(command)
      case command.fetch("type")
      when "M", "L"
        [command["type"], *point(command)].join(" ")
      when "Q"
        ["Q", *point(command.fetch("begin")), *point(command.fetch("end"))].join(" ")
      when "C"
        ["C", *point(command.fetch("begin")), *point(command.fetch("mid")), *point(command.fetch("end"))].join(" ")
      else
        raise ArgumentError, "unknown outline command #{command["type"].inspect}"
      end
    end

    def track(points)
      corners = points.map { |point| point(point) }
      corners.each_cons(2).flat_map { |from, to| stretch(from, to) }.push(corners.last)
    end

    def stretch(from, to)
      run = to.zip(from).map { |ahead, behind| ahead - behind }
      pieces = [(Math.hypot(*run) / STEP).ceil, 1].max
      Array.new(pieces) { |index| from.zip(run).map { |start, span| (start + (span * index / pieces.to_f)).round } }
    end

    def point(point)
      [(Float(point.fetch("x")) * SCALE).round, (BASELINE - (Float(point.fetch("y")) * SCALE)).round]
    end
  end
end
