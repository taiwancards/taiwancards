# frozen_string_literal: true

module Huayu
  class MetroLabels
    FONT = 12
    HEIGHT = 15
    LATIN = 0.62
    MARGIN = 1.5
    DOT = 7
    REACHES = [10, 20, 32, 46, 62].freeze
    ANGLES = [0, 90, 180, 270, 45, 135, 225, 315]
      .map { |degrees| degrees * Math::PI / 180 }
      .freeze
    SLANT = 0.35
    CONFLICT = 1000
    CROSSING = 60
    TRACK = 7
    STRAY = 25
    CLOSER = 6
    PASSES = 20
    SPAN = 170

    Spot = Data.define(:left, :top, :right, :bottom, :from, :to, :base) do
      def overlaps?(other)
        left < other.right && other.left < right && top < other.bottom && other.top < bottom
      end

      def distance(point)
        x, y = point
        Math.hypot(x - x.clamp(left, right), y - y.clamp(top, bottom))
      end

      def covers?(point, radius) = distance(point) < radius

      def cut_by?(start, finish)
        return true if inside?(start) || inside?(finish)

        corners = [[left, top], [right, top], [right, bottom], [left, bottom]]
        corners.each_with_index.any? { |corner, index|
          Geometry.cross?(start, finish, corner, corners[(index + 1) % 4])
        }
      end

      def inside?(point) = point[0].between?(left, right) && point[1].between?(top, bottom)

      def x = (left + right) / 2.0

      def y = (top + bottom) / 2.0
    end

    module Geometry
      module_function

      def side(a, b, c) = ((b[0] - a[0]) * (c[1] - a[1])) - ((b[1] - a[1]) * (c[0] - a[0]))

      def cross?(a, b, c, d)
        (side(a, b, c) * side(a, b, d)).negative? && (side(c, d, a) * side(c, d, b)).negative?
      end

      def distance(point, start, finish)
        dx = finish[0] - start[0]
        dy = finish[1] - start[1]
        length = (dx * dx) + (dy * dy)
        share = length.zero? ? 0 : ((((point[0] - start[0]) * dx) + ((point[1] - start[1]) * dy)) / length).clamp(0, 1)
        Math.hypot(point[0] - (start[0] + (share * dx)), point[1] - (start[1] + (share * dy)))
      end
    end

    def self.width(text) = text.each_char.sum { |char| char.ascii_only? ? FONT * LATIN : FONT }

    def initialize(points:, names:, tracks:, width:, height:)
      @points = points
      @names = names
      @tracks = tracks
      @width = width
      @height = height
    end

    def call
      @near = @points.to_h { |id, point| [id, neighbors(id, point)] }
      @spots = @points.to_h { |id, point| [id, candidates(id, point)] }
      @chosen = {}
      order = @points.keys.sort_by { |id| -@near[id].size }
      PASSES.times do
        moved = order.count { |id| settle(id) }
        break if moved.zero?
      end

      @chosen
    end

    private

    def settle(id)
      best = cheapest(id)
      return false if @chosen[id].equal?(best)

      @chosen[id] = best
      true
    end

    def cheapest(id)
      others = @near[id].filter_map { |other| @chosen[other] }
      lowest = Float::INFINITY
      @spots[id].reduce(nil) do |best, spot|
        break best if spot.base >= lowest

        total = cost(spot, others)
        next best if total >= lowest

        lowest = total
        spot
      end
    end

    def cost(spot, others)
      others.sum(spot.base) do |other|
        penalty = spot.overlaps?(other) ? CONFLICT : 0
        penalty += CONFLICT if spot.from && other.cut_by?(spot.from, spot.to)
        penalty += CONFLICT if other.from && spot.cut_by?(other.from, other.to)
        penalty += CROSSING if spot.from && other.from && Geometry.cross?(spot.from, spot.to, other.from, other.to)
        penalty
      end
    end

    def candidates(id, point)
      text_width = self.class.width(@names.fetch(id))
      dots = @near[id].map { |other| @points[other] }
      tracks = @tracks.select { |start, finish| Geometry.distance(point, start, finish) < SPAN }
      REACHES
        .product(ANGLES)
        .filter_map { |reach, angle| spot(point, text_width, reach, angle, dots, tracks) }
        .sort_by(&:base)
    end

    def spot(point, text_width, reach, angle, dots, tracks)
      cos = Math.cos(angle)
      sin = Math.sin(angle)
      tip = [point[0] + (cos * reach), point[1] + (sin * reach)]
      left = tip[0] - (text_width * share(cos)) - MARGIN
      top = tip[1] - (HEIGHT * share(sin))
      right = left + text_width + (MARGIN * 2)
      bottom = top + HEIGHT
      return if left.negative? || top.negative? || right > @width || bottom > @height

      leader = reach > REACHES.first
      from = [point[0] + (cos * DOT), point[1] + (sin * DOT)]
      box = Spot.new(left:, top:, right:, bottom:, from: (from if leader), to: (tip if leader), base: 0)
      box.with(base: reach + (ANGLES.index(angle) * 0.3) + obstacles(box, point, dots, tracks))
    end

    def share(component)
      return 0 if component > SLANT
      return 1 if component < -SLANT

      0.5
    end

    def obstacles(box, own, dots, tracks)
      blocked = dots.count do |point|
        box.covers?(point, DOT) || (box.from && Geometry.distance(point, box.from, box.to) < DOT)
      end

      nearest = box.from ? 0 : box.distance(own)
      stray = dots.count { |point| box.distance(point) < nearest + CLOSER }
      (blocked * CONFLICT) + (stray * STRAY) + (tracks.count { |start, finish| box.cut_by?(start, finish) } * TRACK)
    end

    def neighbors(id, point)
      @points.keys.select do |other|
        other != id && (@points[other][0] - point[0]).abs < SPAN * 2 && (@points[other][1] - point[1]).abs < SPAN
      end
    end
  end
end
