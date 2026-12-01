# frozen_string_literal: true

require "rails_helper"

RSpec.describe Render::Cloudflare do
  it "asks Cloudflare to drop one hostname's copies" do
    cloudflare = described_class.new
    allow(cloudflare).to(receive(:post).and_return(true))

    expect(cloudflare.purge_hosts(["study.taiwancards.app", "", "study.taiwancards.app"])).to(be(true))
    expect(cloudflare).to(have_received(:post).with({hosts: ["study.taiwancards.app"]}))
  end

  it "sends nothing when there is no host to purge" do
    cloudflare = described_class.new
    allow(cloudflare).to(receive(:post))

    expect(cloudflare.purge_hosts([])).to(be(false))
    expect(cloudflare).not_to(have_received(:post))
  end
end
