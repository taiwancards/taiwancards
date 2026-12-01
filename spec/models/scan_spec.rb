# frozen_string_literal: true

require "rails_helper"

RSpec.describe Scan do
  let(:user) { create(:user, time_zone: "America/Los_Angeles") }

  def scan(**attributes)
    described_class.create!(
      {user:, day: described_class.learner_day(user), bytes: 1000, width: 800, height: 600}.merge(attributes)
    )
  end

  it "counts the day in the learner's own zone" do
    travel_to(Time.utc(2026, 11, 24, 3, 0)) do
      expect(described_class.learner_day(user)).to(eq(Date.new(2026, 11, 23)))
    end
  end

  it "leaves ten scans a day and gives back the ones that failed on our side" do
    3.times { scan(state: :done) }
    scan(state: :running).fail!("timeout")
    scan(state: :running).fail!("refused")

    expect(described_class.remaining(user)).to(eq(6))
  end

  it "lets only one runner claim a queued scan" do
    record = scan

    expect(record.claim!).to(be(true))
    expect(described_class.find(record.id).claim!).to(be(false))
  end

  it "settles a scan only once" do
    record = scan(state: :running)

    expect(record.fail!("interrupted")).to(be(true))
    expect(record.finish!(text: "好", legibility: "clear", changed: [], usage: {})).to(be(false))
    expect(record.reload).to(be_failed)
  end

  it "fails scans left behind by a restart and gives their slots back" do
    left = travel_to(5.minutes.ago) { scan(state: :running) }
    fresh = scan(state: :running)

    described_class.reap_stale

    expect(left.reload).to(have_attributes(state: "failed", failure: "interrupted", counted: false))
    expect(fresh.reload).to(be_running)
  end

  it "forgets the network fingerprint after a day but keeps the text and the count" do
    old = travel_to(25.hours.ago) do
      scan(state: :done, text: "藥袋", edited_text: "藥袋子", changed_chars: ["药"], client_digest: "abc")
    end

    recent = scan(state: :done, text: "菜單", client_digest: "def")

    described_class.purge_expired

    expect(old.reload).to(
      have_attributes(
        text: "藥袋",
        edited_text: "藥袋子",
        changed_chars: ["药"],
        client_digest: nil,
        state: "done"
      )
    )
    expect(recent.reload).to(have_attributes(text: "菜單", client_digest: "def"))
    expect(described_class.where(user:).counted.count).to(eq(2))
  end

  it "keeps texts with the account and clears the fingerprint after a day, as one policy" do
    expect(described_class::RETENTION).to(have_attributes(text_rule: :kept, fingerprint_hours: 24))
    expect(described_class::RETENTION).to(be_texts_kept)
  end

  it "deletes the texts but keeps the stored analysis under a policy that drops them" do
    policy = Scans::Retention.new(fingerprint_for: 24.hours, text_rule: :deleted, text_for: 24.hours)
    stub_const("Scan::RETENTION", policy)
    terms = {"words" => {"藥袋" => 1}, "characters" => {}, "unknown" => {}, "runs" => {}}
    old = travel_to(25.hours.ago) {
      scan(state: :done, text: "藥袋", edited_text: "藥袋子", client_digest: "abc", terms:)
    }
    recent = scan(state: :done, text: "菜單")

    described_class.purge_expired

    expect(old.reload).to(have_attributes(text: nil, edited_text: nil, client_digest: nil, terms:))
    expect(recent.reload.text).to(eq("菜單"))
  end

  it "refuses a policy it cannot carry out" do
    expect { Scans::Retention.new(fingerprint_for: 1.hour, text_rule: :sold) }.to(raise_error(ArgumentError))
    expect { Scans::Retention.new(fingerprint_for: 1.hour, text_rule: :deleted) }.to(raise_error(ArgumentError))
  end

  it "reads the learner's edit as the final text, and the recognized text until there is one" do
    record = scan(state: :done, text: "溫泉")

    expect(record.final_text).to(eq("溫泉"))
    expect(record).not_to(be_edited)

    record.update!(edited_text: "溫泉旅館")
    expect(record.final_text).to(eq("溫泉旅館"))
    expect(record).to(be_edited)
  end

  it "keeps an edit only when it differs from what was recognized, and reads it again" do
    create(:lexeme, kind: :word, text: "溫泉", meanings: {"en" => "hot spring"})
    record = scan(state: :done, text: "溫泉")

    expect(record.keep_edit!("  溫泉\r\n")).to(be(false))
    expect(record.reload.edited_text).to(be_nil)
    record.update!(text: "這裡是溫泉")
    expect(record.keep_edit!("这里是溫泉")).to(be(false))
    record.update!(text: "溫泉")
    expect(record.reload.edited_text).to(be_nil)

    expect(record.keep_edit!("溫泉\r\n湯屋")).to(be(true))
    expect(record.reload).to(have_attributes(edited_text: "溫泉\n湯屋", terms_at: be_present))
    expect(record.terms["words"]).to(eq("溫泉" => 1))
    expect(record.terms["runs"]).to(eq("湯屋" => {"count" => 1, "example" => "湯屋"}))
    expect(record.keep_edit!("溫泉\n湯屋")).to(be(false))

    expect(record.keep_edit!("溫泉")).to(be(true))
    expect(record.reload.edited_text).to(be_nil)
    expect(record.terms["runs"]).to(eq({}))
  end

  it "goes with the account, the texts included" do
    scan(state: :done, text: "藥袋", edited_text: "藥袋子")

    expect { user.destroy! }.to(change(described_class, :count).by(-1))
    expect(described_class.where(text: "藥袋")).to(be_empty)
  end
end
