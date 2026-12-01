# frozen_string_literal: true

require "rails_helper"

RSpec.describe ChangelogEdge do
  let(:cloudflare) { instance_double(Render::Cloudflare, purge: true) }

  before { allow(Render::Cloudflare).to(receive(:new).and_return(cloudflare)) }

  it "purges the history page of every language" do
    expect(described_class.new(base: "https://example.test/").purge).to(be(true))

    urls = Locales::ALL.map { |code| "https://example.test/#{code}/changelog" }
    expect(cloudflare).to(have_received(:purge).with(urls).once)
  end

  it "purges nothing without an address" do
    expect(described_class.new(base: nil).purge).to(be(false))
    expect(cloudflare).not_to(have_received(:purge))
  end
end
