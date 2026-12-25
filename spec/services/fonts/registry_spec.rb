# frozen_string_literal: true

require "rails_helper"

RSpec.describe Fonts::Registry do
  it "describes every font in all six languages" do
    locales = I18n.available_locales.map(&:to_s)

    described_class.all.each do |typeface|
      expect(typeface.seen.keys).to(match_array(locales))
      expect(typeface.suits.keys).to(match_array(locales))
      expect(typeface.reason.keys).to(match_array(typeface.recommended? ? locales : []))
      expect(typeface.note.keys).to(match_array(locales)) if typeface.note.any?
      expect(described_class::CATEGORIES).to(include(typeface.category))
    end
  end

  it "has the built stylesheet and sample of every font in the tree" do
    described_class.all.each do |typeface|
      directory = typeface.default? ? "app" : "vendor"
      css = Rails.root.join(directory, "assets/stylesheets/#{typeface.stylesheet}.css").read

      expect(css).to(match(/font-family: ['"]#{typeface.family}['"];/))
      expect(css).to(include(":root[data-han-font=\"#{typeface.id}\"]")) unless typeface.default?
      expect(css).to(include(typeface.file)) if typeface.whole?
      expect(Fonts::Sample::DIRECTORY.join(typeface.sample_asset)).to(exist)
    end
  end

  it "serves a font with a reserved name under another one" do
    reserved = /huninn|chenyu|luoyan|jason|cubic|source|粉圓|辰宇|落雁|清松|俐方/i

    described_class.all.select(&:sliced?).each { |typeface| expect(typeface.family).not_to(match(reserved)) }
  end

  it "falls back to the default font for an unknown id" do
    expect(described_class.resolve("gone").id).to(eq("tw_kai"))
  end

  it "hands out what a page needs to load a whole font on demand" do
    seal = described_class.find("chongxi_seal")

    expect(seal.on_demand).to(
      include(url: FontAssets.url_for(seal.file), bytes: 21_817_868, megabytes: 20.9, family: "Chong Xi Small Seal")
    )
    expect(seal.on_demand[:credit]).to(include(maker: "中央研究院 · Academia Sinica", license: "CC BY-ND 3.0 TW"))
    expect(described_class.default.on_demand).to(be_nil)
  end

  it "tells the files of one font from the files of another" do
    iansui = described_class.find("iansui")

    expect(iansui.built_file?("iansui-core-1a2b3c4d.woff2")).to(be(true))
    expect(described_class.default.built_file?("tw-kai-198-1a2b3c4d.woff2")).to(be(true))
    expect(iansui.built_file?("iansui-round-core-1a2b3c4d.woff2")).to(be(false))
    expect(described_class.find("taipei_sans").built_file?("taipei-sans-700-01-1a2b3c4d.woff2")).to(be(true))
    expect(described_class.find("moe_li").built_file?("moe-li-1a2b3c4d.ttf")).to(be(true))
  end
end
