# frozen_string_literal: true

module Huayu
  class CopybookLayout
    WIDTH = 190
    HEIGHT = 280
    HEAD = 8
    FOOT = 8
    MARK = 4
    BODY = HEIGHT - HEAD - FOOT - MARK
    PEN_WIDTH = 168
    BORDER = 0.4
    RULER = 100
    LARGE = 30

    PEN_COLUMNS = {15 => 8, 20 => 6, 25 => 5}.freeze
    STEPS_PER_COLUMN = 1.4
    PEN_PAGES = 5
    LARGE_PAGES = 10
    LARGE_CHARACTERS = 60
    CAPTIONS = {30 => 2.4, 40 => 3}.freeze
    CAPTION = 4

    CELLS = [15, 20, 25, 30, 40, 57, 60, 70, 73, 75, 80].freeze
    UNSOURCED_CELLS = [25, 30, 40].freeze
    SIZES = [15, 20, 30, 40, 60, 80].freeze
    GRIDS = %w[tian mi jiugong none].freeze
    GRAYS = %w[light medium dark black].freeze
    SCRIPTS = %w[regular clerical seal].freeze
    ROWS = (0..10)
    TOOLS = {
      "pen" => {},
      "brush_pen" => {preset: "sizes"},
      "marker" => {preset: "sizes"},
      "brush" => {cell: 70, grid: "jiugong", gray: "black"}
    }.freeze
    CONTEST = {script: "regular", grid: "none", traced: 0, empty: 0}.freeze
    PRESETS = {
      "sizes" => {script: "regular"},
      "contest_school" => {cell: 70, **CONTEST},
      "contest_adult" => {cell: 80, **CONTEST},
      "ruler" => {script: "regular"}
    }.freeze
    DEFAULTS = {script: "regular", grid: "tian", cell: 20, gray: "medium"}.freeze

    attr_reader :chosen, :tool, :preset

    def initialize(params = {}, scripts = SCRIPTS)
      asked = params.to_h.symbolize_keys
      @chosen = {
        tool: listed(asked[:tool], TOOLS.keys),
        script: listed(asked[:script], scripts),
        grid: listed(asked[:grid], GRIDS),
        cell: listed(asked[:cell], CELLS.map(&:to_s))&.to_i,
        gray: listed(asked[:gray], GRAYS),
        traced: listed(asked[:traced], ROWS.map(&:to_s))&.to_i,
        empty: listed(asked[:empty], ROWS.map(&:to_s))&.to_i,
        preset: listed(asked[:preset], PRESETS.keys)
      }.compact
      @tool = chosen[:tool]
      advice = TOOLS.fetch(tool, {})
      @preset = chosen[:preset] || (advice[:preset] unless chosen.key?(:cell))
      @settings = {**DEFAULTS, **advice.except(:preset), **chosen, **PRESETS.fetch(@preset, {})}
    end

    def script = @settings[:script]

    def grid = @settings[:grid]

    def cell = @settings[:cell]

    def gray = @settings[:gray]

    def regular? = script == "regular"

    def large? = cell >= LARGE

    def contest? = preset.to_s.start_with?("contest_")

    def sizes? = preset == "sizes"

    def ruler? = preset == "ruler"

    def columns = large? ? WIDTH / cell : PEN_COLUMNS.fetch(cell)

    def rows = large? ? (BODY / (cell + caption)).floor : ((pen_body - steps_height) / cell).floor

    def caption = CAPTIONS.fetch(cell, CAPTION)

    def steps_height = regular? ? (STEPS_PER_COLUMN * PEN_WIDTH / columns).round(2) : 0

    def grid_height = (steps_height + (cell * (1 + traced + empty)) + (2 * BORDER)).round(2)

    def traced = @traced ||= (@settings[:traced] || default_traced).clamp(0, room)

    def empty = @empty ||= (@settings[:empty] || default_empty).clamp(0, room - traced)

    def cells_per_character = 1 + traced + empty

    def per_page
      return columns unless large?

      return (columns / cells_per_character) * rows if cells_per_character <= columns

      rows / rows_per_character
    end

    def rows_per_character = (cells_per_character.to_f / columns).ceil

    def per_part
      return per_page * PEN_PAGES unless large?

      per_page * (LARGE_CHARACTERS / per_page).clamp(1, LARGE_PAGES)
    end

    def pages_for(count) = (count.to_f / per_page).ceil

    def cells_wide(size) = WIDTH / size

    private

    def listed(value, options) = value.to_s.then { |text| text if options.include?(text) }

    def pen_body = BODY - (2 * BORDER)

    def room = (large? ? columns * rows : rows) - 1

    def default_traced
      return 3 unless large?

      [columns / 2, 2].min
    end

    def default_empty
      return [room - traced, ROWS.max].min unless large?

      columns - 1 - traced
    end
  end
end
