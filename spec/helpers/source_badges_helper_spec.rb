# frozen_string_literal: true

require "rails_helper"

RSpec.describe SourceBadgesHelper do
  it "shows no internal source name" do
    ["Common words", "NAER terms", "Taiwan places", "Song vocabulary"].each do |source|
      expect(helper.source_badge(source)).to(be_nil)
    end
  end

  it "keeps the names of the Ministry's lists" do
    badge = Nokogiri::HTML5.fragment(helper.source_badge("MOE 常用字"))

    expect(badge.text).to(eq("MOE 常用字"))
    expect(badge.at_css("[lang='zh-TW']").text).to(eq("常用字"))
  end
end
