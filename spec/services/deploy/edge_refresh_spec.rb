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

  it "never schedules a purge outside a hosted production boot" do
    expect(described_class.later(delay: 0)).to(be_nil)
  end

  it "counts a boot as hosted on Render and under Kamal, and nowhere else" do
    allow(ENV).to(receive(:[]).and_call_original)
    markers = {"RENDER" => nil, "KAMAL_VERSION" => nil}
    states = [markers, markers.merge("RENDER" => "true"), markers.merge("KAMAL_VERSION" => "abc123")].map do |state|
      state.each { |name, value| allow(ENV).to(receive(:[]).with(name).and_return(value)) }
      described_class.hosted?
    end

    expect(states).to(eq([false, true, true]))
  end
end
