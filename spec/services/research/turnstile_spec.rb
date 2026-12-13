# frozen_string_literal: true

require "rails_helper"

RSpec.describe Research::Turnstile do
  let(:posts) { [] }
  let(:answer) { {"success" => true, "hostname" => "study.taiwancards.app"} }

  before do
    allow_any_instance_of(Net::HTTP).to(receive(:request)) do |http, req|
      posts <<
        {host: http.address, path: req.path, body: URI.decode_www_form(req.body).to_h, timeout: http.read_timeout}
      instance_double(Net::HTTPOK, code: "200", body: answer.to_json)
    end
  end

  it "asks Cloudflare with the secret and the visitor's token" do
    expect(described_class.new(secret: "real-secret").verify("token-1", host: "study.taiwancards.app")).to(be(true))
    expect(posts.sole).to(
      include(
        host: "challenges.cloudflare.com",
        path: "/turnstile/v0/siteverify",
        body: {"secret" => "real-secret", "response" => "token-1"}
      )
    )
    expect(posts.sole[:timeout]).to(be <= 5)
  end

  it "refuses a token solved on someone else's site" do
    expect(described_class.new(secret: "real-secret").verify("token-1", host: "evil.example")).to(be(false))
  end

  context("with the always-pass test secret") do
    let(:answer) { {"success" => true, "hostname" => "example.com"} }

    it "accepts the hostname Cloudflare reports for test keys" do
      verifier = described_class.new(secret: described_class::TEST_SECRET_KEY)

      expect(verifier.verify("XXXX.DUMMY.TOKEN.XXXX", host: "localhost")).to(be(true))
    end
  end

  context("when Cloudflare says no") do
    let(:answer) { {"success" => false, "error-codes" => ["invalid-input-response"]} }

    it "refuses" do
      expect(described_class.new(secret: "real-secret").verify("token-1", host: "study.taiwancards.app")).to(be(false))
    end
  end

  it "refuses without asking when there is no token or no secret" do
    expect(described_class.new(secret: "real-secret").verify("", host: "a")).to(be(false))
    expect(described_class.new(secret: "real-secret").verify(["x"], host: "a")).to(be(false))
    expect(described_class.new(secret: nil).verify("token", host: "a")).to(be(false))
    expect(posts).to(be_empty)
  end

  it "refuses when Cloudflare cannot be reached" do
    allow_any_instance_of(Net::HTTP).to(receive(:request).and_raise(Net::OpenTimeout))

    expect(described_class.new(secret: "real-secret").verify("token-1", host: "a")).to(be(false))
  end

  it "uses the test keys outside production and nothing in production without its own" do
    allow(ENV).to(receive(:[]).and_call_original)
    allow(ENV).to(receive(:[]).with("TURNSTILE_SITE_KEY").and_return(nil))
    allow(ENV).to(receive(:[]).with("TURNSTILE_SECRET_KEY").and_return(nil))

    expect(described_class.site_key).to(eq(described_class::TEST_SITE_KEY))
    expect(described_class).to(be_configured)

    allow(Rails.env).to(receive(:production?).and_return(true))
    expect(described_class.site_key).to(be_nil)
    expect(described_class).not_to(be_configured)
  end
end
