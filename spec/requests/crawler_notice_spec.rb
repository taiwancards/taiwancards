# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Notice for crawlers", :no_auth do
  it "points scripts to the downloads and the licenses without showing anything to readers" do
    get("/en/dict")

    page = Nokogiri::HTML(response.body)
    notice = page.xpath("//comment()").map(&:text).find { |text| text.include?("llms.txt") }
    expect(notice).to(include("license", "/en/licenses", "/robots.txt"))
    expect(page.text).not_to(include("llms.txt"))
    expect(page.at_css("link[rel=license]")["href"]).to(end_with("/en/licenses"))
  end
end
