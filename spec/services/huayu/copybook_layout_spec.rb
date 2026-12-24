# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CopybookLayout do
  def layout(params = {}) = described_class.new(params)

  def body_height(layout)
    return layout.grid_height unless layout.large?

    layout.rows * (layout.cell + layout.caption)
  end

  def width(layout) = layout.large? ? layout.columns * layout.cell : described_class::PEN_WIDTH

  it "keeps the school sheet as it was when nothing is asked for" do
    sheet = layout

    expect([sheet.cell, sheet.columns, sheet.traced, sheet.empty, sheet.per_page, sheet.per_part]).to(
      eq([20, 6, 3, 7, 6, 30])
    )
    expect([sheet.script, sheet.grid, sheet.gray]).to(eq(%w[regular tian medium]))
  end

  {
    15 => [8, 15, 8],
    20 => [6, 11, 6],
    25 => [5, 8, 5],
    30 => [6, 8, 8],
    40 => [4, 6, 6],
    57 => [3, 4, 4],
    60 => [3, 4, 4],
    70 => [2, 3, 3],
    73 => [2, 3, 3],
    75 => [2, 3, 3],
    80 => [2, 3, 3]
  }.each do |cell, (columns, rows, per_page)|
    it "fits #{cell} mm squares on the page" do
      sheet = layout("cell" => cell.to_s)

      expect([sheet.columns, sheet.rows, sheet.per_page]).to(eq([columns, rows, per_page]))
      expect(body_height(sheet)).to(be <= described_class::BODY)
      expect(width(sheet)).to(be <= described_class::WIDTH)
      expect(sheet.per_part % sheet.per_page).to(eq(0))
    end
  end

  it "never lets the rows asked for run off the page" do
    described_class::CELLS.each do |cell|
      %w[regular clerical].each do |script|
        sheet = layout("cell" => cell.to_s, "traced" => "10", "empty" => "10", "script" => script)

        expect(sheet.per_page).to(be >= 1)
        expect(body_height(sheet)).to(be <= described_class::BODY, "#{cell} #{script}")
        expect(sheet.cells_per_character).to(be <= (sheet.large? ? sheet.columns * sheet.rows : sheet.rows))
      end
    end
  end

  it "takes a safe value for any junk" do
    junk = {
      "cell" => "21",
      "grid" => ["mi"],
      "gray" => {"a" => "b"},
      "traced" => "-1",
      "empty" => "99",
      "script" => "running"
    }
    sheet = layout(junk.merge("tool" => "axe", "preset" => "none"))

    expect(sheet.chosen).to(be_empty)
    expect([sheet.cell, sheet.grid, sheet.gray, sheet.traced, sheet.empty, sheet.script]).to(
      eq([20, "tian", "medium", 3, 7, "regular"])
    )
  end

  it "lets the tool advise and the student decide" do
    expect([layout("tool" => "brush").cell, layout("tool" => "brush").grid]).to(eq([70, "jiugong"]))
    expect(layout("tool" => "brush", "cell" => "80", "grid" => "mi").then { |sheet| [sheet.cell, sheet.grid] }).to(
      eq([80, "mi"])
    )
    expect(layout("tool" => "marker")).to(be_sizes)
    expect(layout("tool" => "marker", "cell" => "40")).not_to(be_sizes)
  end

  it "puts fifty characters of the school contest on nine plain pages of one part" do
    sheet = layout("preset" => "contest_school", "grid" => "mi", "traced" => "5")

    expect([sheet.cell, sheet.grid, sheet.per_page, sheet.pages_for(50)]).to(eq([70, "none", 6, 9]))
    expect(sheet.per_part).to(be >= 50)
  end

  it "fits one row of every size on the page of sizes" do
    captions = 2.4 * described_class::SIZES.size

    expect(described_class::SIZES.sum + captions).to(be <= described_class::BODY)
  end

  it "offers a script only when it can be printed" do
    expect(described_class.new({"script" => "clerical"}, %w[regular]).script).to(eq("regular"))
  end
end
