# frozen_string_literal: true

require "rails_helper"

RSpec.describe Scans::Reread do
  let(:user) { create(:user) }

  it "starts once, re-reads every readable text in the background and records when it finished" do
    scan = Scan.create!(user:, day: Date.current, bytes: 1, width: 1, height: 1, state: :done, text: "溫泉湯屋")
    Scan.create!(user:, day: Date.current, bytes: 1, width: 1, height: 1, state: :failed, failure: "timeout")
    expect(described_class.status.state).to(eq(:idle))

    expect(described_class.start!).to(be(true))
    expect(described_class.status).to(be_running)
    expect(described_class.start!).to(be(false))
    expect(enqueued_jobs.count { |job| job["job_class"] == "ScanRereadJob" }).to(eq(1))

    create(:lexeme, kind: :word, text: "溫泉", meanings: {"en" => "hot spring"})
    Huayu::TextAnalyzer.reset_vocabulary!
    expect(described_class.run).to(eq(1))

    expect(scan.reload.terms).to(
      include("words" => {"溫泉" => 1}, "runs" => {"湯屋" => {"count" => 1, "example" => "溫泉湯屋"}})
    )
    status = described_class.status
    expect(status).to(have_attributes(state: :finished, scans: 1))
    expect(status.finished_at).to(be_within(5.seconds).of(Time.current))
    expect(described_class.start!).to(be(true))
  end

  it "calls a re-read that never finished interrupted, and lets it start again" do
    travel_to(3.hours.ago) { described_class.start! }

    expect(described_class.status.state).to(eq(:interrupted))
    expect(described_class.start!).to(be(true))
  end

  it "goes on past a text it cannot read" do
    Scan.create!(user:, day: Date.current, bytes: 1, width: 1, height: 1, state: :done, text: "壞")
    good = Scan.create!(user:, day: Date.current, bytes: 1, width: 1, height: 1, state: :done, text: "好")
    reader = Scans::Terms.new
    allow(Scans::Terms).to(receive(:new).and_return(reader))
    allow(reader).to(receive(:call).and_call_original)
    allow(reader).to(receive(:call).with("壞").and_raise(ActiveRecord::StatementInvalid, "boom"))

    described_class.start!
    described_class.run

    expect(good.reload.terms).to(be_present)
    expect(described_class.status.state).to(eq(:finished))
  end
end
