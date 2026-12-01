# frozen_string_literal: true

module Huayu
  class StrokeSource
    def self.call(xml) = new(xml).strokes

    def initialize(xml)
      @document = Nokogiri::XML(xml, &:strict)
    end

    def strokes
      word = @document.root
      raise ArgumentError, "root is #{word&.name.inspect}, not Word" unless word&.name == "Word"

      strokes = word.element_children.map { |node| stroke(node) }
      raise ArgumentError, "holds no stroke" if strokes.empty?

      strokes
    end

    private

    def stroke(node)
      raise ArgumentError, "unknown element #{node.name} in Word" unless node.name == "Stroke"

      parts = node.element_children
      unknown = parts.map(&:name) - %w[Outline Track]
      raise ArgumentError, "unknown element #{unknown.first} in Stroke" if unknown.any?

      {"outline" => outline(only(parts, "Outline")), "track" => track(only(parts, "Track"))}
    end

    def only(parts, name)
      found = parts.select { |part| part.name == name }
      raise ArgumentError, "a stroke holds #{found.size} #{name} elements" unless found.one?

      found.first.element_children.tap { |children|
        raise ArgumentError, "a stroke has an empty #{name}" if children.empty?
      }
    end

    def outline(elements)
      elements.map do |element|
        case element.name
        when "MoveTo"
          {"type" => "M", **point(element, "x", "y")}
        when "LineTo"
          {"type" => "L", **point(element, "x", "y")}
        when "QuadTo"
          {"type" => "Q", "begin" => point(element, "x1", "y1"), "end" => point(element, "x2", "y2")}
        when "CubicTo"
          {
            "type" => "C",
            "begin" => point(element, "x1", "y1"),
            "mid" => point(element, "x2", "y2"),
            "end" => point(element, "x3", "y3")
          }
        else
          raise ArgumentError, "unknown element #{element.name} in Outline"
        end
      end
    end

    def track(elements) = elements.map { |element| point(element, "x", "y") }

    def point(element, x, y) = {"x" => number(element, x), "y" => number(element, y)}

    def number(element, name)
      value = element[name]
      raise ArgumentError, "#{element.name} has no #{name}" if value.nil?

      Float(value)
    end
  end
end
