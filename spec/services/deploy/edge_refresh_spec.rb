# frozen_string_literal: true

require "rails_helper"

RSpec.describe Deploy::EdgeRefresh do
  let(:cloudflare) { instance_double(Render::Cloudflare, purge_hosts: true, purge_everything: true) }

  before { allow(Render::Cloudflare).to(receive(:new).and_return(cloudflare)) }

  def with_app_url(value)
    original = ENV["APP_URL"]
    ENV["APP_URL"] = value
    yield
  ensure
    ENV["APP_URL"] = original
  end

  it "purges only the app's own host, so audio, fonts and offline packs stay at the edge" do
    with_app_url("https://study.taiwancards.app") { described_class.call }

    expect(cloudflare).to(have_received(:purge_hosts).with(["study.taiwancards.app"]))
    expect(cloudflare).not_to(have_received(:purge_everything))
  end

  it "falls back to purging everything when it cannot tell the app's host" do
    with_app_url(nil) { described_class.call }

    expect(cloudflare).to(have_received(:purge_everything))
  end

  it "never schedules a purge outside a Render production boot" do
    expect(described_class.later(delay: 0)).to(be_nil)
  end
end
