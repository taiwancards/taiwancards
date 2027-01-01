# frozen_string_literal: true

require "rails_helper"

RSpec.describe SignInCode do
  let(:email) { "reader@example.com" }

  it "accepts only plausible addresses and lowercases them" do
    expect(described_class.address("  Reader@Example.COM ")).to(eq(email))
    expect(described_class.address("not an address")).to(be_nil)
    expect(described_class.address("#{"a" * 250}@example.com")).to(be_nil)
  end

  it "issues a six-digit code and keeps only a keyed digest of it" do
    code = described_class.issue(email)

    expect(code).to(match(/\A\d{6}\z/))
    entry = described_class.sole
    expect(entry.digest).not_to(include(code))
    expect(entry.digest).to(eq(described_class.digest(email, code)))
  end

  it "signs in once with the right code, then never again" do
    code = described_class.issue(email)

    expect(described_class.redeem(email, code)).to(be(true))
    expect(described_class.redeem(email, code)).to(be(false))
  end

  it "ignores spaces typed into the code" do
    code = described_class.issue(email)

    expect(described_class.redeem(email, "#{code[0, 3]} #{code[3, 3]}")).to(be(true))
  end

  it "closes a code after five wrong tries, even for the right code" do
    allow(SecureRandom).to(receive(:random_number).and_return(123_456))
    code = described_class.issue(email)
    wrong = "654321"

    5.times { expect(described_class.redeem(email, wrong)).to(be(false)) }
    expect(described_class.redeem(email, code)).to(be(false))
  end

  it "lets a code expire after fifteen minutes" do
    code = described_class.issue(email)

    expect(described_class.redeem(email, code, now: 16.minutes.from_now)).to(be(false))
  end

  it "honors only the latest code for an address" do
    allow(SecureRandom).to(receive(:random_number).and_return(111_111, 222_222))
    now = Time.current
    first = described_class.issue(email, now:)
    second = described_class.issue(email, now: now + 2.minutes)

    expect(described_class.redeem(email, first, now: now + 3.minutes)).to(be(false))
    expect(described_class.redeem(email, second, now: now + 3.minutes)).to(be(true))
  end

  it "makes the same address wait a minute between codes and caps it at five a day" do
    now = Time.current
    described_class.issue(email, now:)

    expect(described_class.issue(email, now: now + 30.seconds)).to(eq(:wait))
    4.times { |i| described_class.issue(email, now: now + ((i + 1) * 2).minutes) }
    expect(described_class.issue(email, now: now + 10.minutes)).to(eq(:limit))
    expect(described_class.issue(email, now: now + 25.hours)).to(match(/\A\d{6}\z/))
  end

  it "stops new addresses at the daily limit for all addresses together, but not known accounts" do
    allow(MailSettings).to(receive(:sign_in_daily_limit).and_return(2))
    described_class.issue("a@example.com")
    described_class.issue("b@example.com")

    expect(described_class.issue("c@example.com")).to(eq(:busy))
    expect(described_class.issue("d@example.com", known: true)).to(match(/\A\d{6}\z/))
  end

  it "counts against the daily mail quota and stops when it is spent" do
    allow(MailSettings).to(receive(:daily_limit).and_return(2))
    described_class.issue("a@example.com")

    expect(MailQuota.left).to(eq(1))
    described_class.issue("b@example.com")
    expect(described_class.issue("c@example.com")).to(eq(:busy))
  end

  it "forgets codes older than a day" do
    described_class.create!(email:, digest: "old", created_at: 2.days.ago)
    described_class.create!(email: "other@example.com", digest: "new", created_at: 2.hours.ago)

    expect(described_class.prune).to(eq(1))
    expect(described_class.pluck(:email)).to(eq(["other@example.com"]))
  end

  it "vanishes with the account" do
    user = create(:user, email:)
    described_class.issue(email)

    user.destroy!

    expect(described_class.where(email:)).to(be_empty)
  end
end
