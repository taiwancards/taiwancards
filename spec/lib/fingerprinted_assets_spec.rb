# frozen_string_literal: true

require "rails_helper"

RSpec.describe FingerprintedAssets do
  def answer(path, status: 200)
    inner = -> (_env) { [status, {"cache-control" => "public, max-age=3600, s-maxage=31536000"}, []] }
    described_class.new(inner).call(Rack::MockRequest.env_for(path))[1]["cache-control"]
  end

  it "lets the browser keep a digested asset for a year without asking again" do
    expect(answer("/assets/application-8e4a0a75.css")).to(eq(described_class::FOREVER))
    expect(answer("/assets/controllers/tabs_controller-a0a21e67.js")).to(eq(described_class::FOREVER))
    expect(answer("/assets/hanzilookup.min-b578ad48.js", status: 304)).to(eq(described_class::FOREVER))
  end

  it "keeps the short browser lifetime on files whose name does not change with their content" do
    %w[/robots.txt /og.png /zhuyin/x.opus /assets/plain.css].each do |path|
      expect(answer(path)).to(eq("public, max-age=3600, s-maxage=31536000"), path)
    end
  end

  it "lets nobody remember that an asset was missing, since the next instance may have it" do
    expect(answer("/assets/gone-8e4a0a75.css", status: 404)).to(eq("no-store"))
    expect(answer("/assets/gone-8e4a0a75.js", status: 500)).to(eq("no-store"))
  end
end
