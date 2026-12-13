# frozen_string_literal: true

require "rails_helper"

RSpec.describe ResearchParticipant do
  it "hands out a long random token and stores nothing about the visitor" do
    participant = described_class.create!(edition: "tw")

    expect(participant.token).to(match(/\A[1-9A-HJ-NP-Za-km-z]{24}\z/))
    expect(described_class.column_names).to(
      contain_exactly(
        "id",
        "token",
        "edition",
        "contact_left",
        "background",
        "comment",
        "batches_done",
        "source_code",
        "consented_at",
        "created_at",
        "updated_at"
      )
    )
  end

  it "belongs to exactly one known edition" do
    expect(build(:research_participant, edition: "hk")).not_to(be_valid)
    expect { described_class.insert!({token: "t" * 24, edition: "hk"}) }.to(raise_error(ActiveRecord::CheckViolation))
  end

  it "asks each edition its own questions, Mainland provinces in standard Simplified names" do
    expect(described_class::BACKGROUND.keys).to(match_array(described_class::EDITIONS))
    expect(described_class::BACKGROUND.fetch("cn").keys).to(
      eq(%w[age grew_up outside_stay taiwan_media text_work gender])
    )
    expect(described_class::MAINLAND_PLACES.length).to(eq(33))
    expect(described_class::MAINLAND_PLACES.last(2)).to(eq(%w[hk_mo_tw abroad]))
    expect(described_class::MAINLAND_PLACES).to(
      include("内蒙古自治区", "广西壮族自治区", "黑龙江省", "重庆市")
    )
    expect(described_class::REQUIRED).to(eq("tw" => %w[age grew_up china_stay], "cn" => %w[age grew_up outside_stay]))
    described_class::REQUIRED.each do |edition, fields|
      expect(fields - described_class::BACKGROUND.fetch(edition).keys).to(be_empty)
    end
  end

  it "labels every answer in the copy of its edition unless the value labels itself" do
    described_class::BACKGROUND.each do |edition, questions|
      copy = Research::Copy.for(edition)
      questions.each do |field, values|
        expect(copy.dig("questions", field)).to(be_present, "#{edition} #{field}")
        values.grep(/\A[a-z_]/).each do |value|
          expect(copy.dig("options", field, value)).to(be_present, "#{edition} #{field} #{value}")
        end
      end
    end
  end

  it "keeps a Mainland participant to Mainland answers" do
    participant = create(:research_participant, :mainland)

    participant.answer!("grew_up" => "臺南市", "china_stay" => "never", "taiwan_media" => "sometimes")

    expect(participant.background).to(
      eq("age" => "18-24", "grew_up" => "四川省", "outside_stay" => "never", "taiwan_media" => "sometimes")
    )
  end

  it "takes one contact from a participant who has finished a batch" do
    fresh = create(:research_participant)
    done = create(:research_participant, batches_done: 1)

    expect(fresh.leave_contact!).to(be(false))
    expect(done.leave_contact!).to(be(true))
    expect(done.leave_contact!).to(be(false))
    expect(done.reload.contact_left).to(be(true))
    expect(fresh.reload.contact_left).to(be(false))
  end

  it "keeps only the questions and answers it knows" do
    participant = described_class.create!(edition: "tw")

    participant.answer!(
      "age" => "30-34",
      "grew_up" => "臺南市",
      "gender" => "robot",
      "email" => "a@b.c",
      "home_languages" => %w[taiwanese hakka klingon taiwanese]
    )
    participant.answer!("age" => "99", "home_languages" => %w[klingon])

    expect(participant.background).to(
      eq("age" => "30-34", "grew_up" => "臺南市", "home_languages" => %w[taiwanese hakka])
    )
  end

  it "merges new answers into old ones and forgets an answer taken back" do
    participant = create(:research_participant)

    participant.answer!("father" => "taiwan")
    participant.answer!("father" => nil, "mother" => "hk_macau")

    expect(participant.background).to(include("age" => "25-29", "mother" => "hk_macau"))
    expect(participant.background).not_to(have_key("father"))
  end

  it "ignores a background that is not a set of answers" do
    participant = create(:research_participant)

    expect { participant.answer!("not a hash") }.not_to(change { participant.reload.background })
  end

  it "counts each finished batch once however often it is reported" do
    participant = create(:research_participant)

    3.times { participant.finish!(1) }
    participant.finish!(3)
    participant.finish!(2)

    expect(participant.batches_done).to(eq(2))
    expect(participant.next_batch).to(eq(3))
  end

  it "sorts ages into three coarse groups and turns minors away" do
    expect(described_class.age_group("18-24")).to(eq("young"))
    expect(described_class.age_group("40-44")).to(eq("middle"))
    expect(described_class.age_group("65+")).to(eq("older"))
    expect(described_class.age_group("under18")).to(be_nil)
    expect(build(:research_participant, background: {"age" => "under18"})).not_to(be_adult)
  end

  it "keeps a trimmed comment and drops an empty one" do
    participant = create(:research_participant)

    participant.remark!("  很有趣  ")
    expect(participant.comment).to(eq("很有趣"))

    participant.remark!("   ")
    expect(participant.comment).to(be_nil)
  end

  it "takes its ratings with it when it goes" do
    rating = create(:research_rating)

    rating.participant.destroy!

    expect(ResearchRating.count).to(eq(0))
  end
end
