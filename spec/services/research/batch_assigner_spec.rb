# frozen_string_literal: true

require "rails_helper"

RSpec.describe Research::BatchAssigner do
  let(:items) { research_items(origin: 40, web: 40) }
  let(:participant) { create(:research_participant) }

  def assign(who = participant, seed: 1, from: items)
    described_class
      .new(who, items: from, random: Random.new(seed))
      .call
  end

  def rate(who, key, verdict: 3) = create(:research_rating, participant: who, item_key: key, verdict:)

  def keys(batch) = batch.items.map(&:key)

  def regular(batch) = keys(batch).grep_v(/\Acheck-/)

  def origin(*numbers) = numbers.map { |n| format("o%04d", n) }

  def web(*numbers) = numbers.map { |n| format("w%04d", n) }

  it "deals four origin, twenty-four web and two checks, one of each kind, never on the first page" do
    10.times do |seed|
      batch = assign(seed:)
      checks = batch.items.each_index.select { |index| batch.items[index].check? }

      expect(batch.items.length).to(eq(described_class::SIZE))
      expect(batch.items.map(&:set).tally).to(eq("origin" => 4, "web" => 24, nil => 2))
      expect(keys(batch).uniq.length).to(eq(30))
      expect(batch.items.filter_map(&:expect)).to(contain_exactly("tw", "cn"))
      expect(checks).to(all(be >= described_class::PAGE))
    end
  end

  it "mixes the two sets rather than dealing one after the other" do
    sets = assign.items.reject(&:check?).map(&:set)

    expect(sets.chunk_while { |a, b| a == b }.count).to(be > 3)
  end

  it "takes the quotas from one place, every edition and stratum adding up to the same batch" do
    expect(described_class::QUOTAS.dig("tw", :set)).to(eq("origin" => 4, "web" => 24))
    expect(described_class::QUOTAS.dig("cn", :set)).to(eq("origin" => 4, "web" => 24))
    expect(described_class::QUOTAS.dig("tw", :group)).to(
      eq(
        "tw_lost" => 6,
        "tw_kept" => 4,
        "tw_k2" => 3,
        "leak_k3" => 6,
        "leak_k2" => 5,
        "origin_tw" => 2,
        "origin_cn" => 2
      )
    )
    expect(described_class::QUOTAS.dig("cn", :group)).to(
      eq(
        "tw_lost" => 7,
        "tw_kept" => 4,
        "tw_k2" => 4,
        "leak_k3" => 5,
        "leak_k2" => 4,
        "origin_tw" => 2,
        "origin_cn" => 2
      )
    )
    expect(described_class::QUOTAS.values.map { |quotas| quotas.fetch(:group).keys.sort }.uniq.length).to(eq(1))
    expect(described_class::QUOTAS.keys).to(match_array(ResearchParticipant::EDITIONS))
    expect(described_class::QUOTAS.values.flat_map(&:values).map { |quotas| quotas.values.sum }.uniq).to(eq([28]))
    expect(described_class::SIZE).to(eq(30))
  end

  context("when every sentence carries a group") do
    let(:quotas) { described_class::QUOTAS.dig("tw", :group) }

    def tally(batch) = batch.items.reject(&:check?).map(&:group).tally

    it "deals each group its quota plus two checks, never on the first page" do
      10.times do |seed|
        batch = assign(seed:, from: research_group_items)
        checks = batch.items.each_index.select { |index| batch.items[index].check? }

        expect(tally(batch)).to(eq(quotas))
        expect(batch.items.length).to(eq(30))
        expect(batch.items.filter_map(&:expect)).to(contain_exactly("tw", "cn"))
        expect(checks).to(all(be >= described_class::PAGE))
      end
    end

    it "shuffles the groups together" do
      groups = assign(from: research_group_items).items.reject(&:check?).map(&:group)

      expect(groups.chunk_while { |a, b| a == b }.map(&:length).max).to(be < 5)
    end

    it "fills an exhausted group from the same set's fullest group" do
      (1..8).each { |n| rate(participant, "leak_k2-#{n}") }

      batch = assign(from: research_group_items("tw_kept" => 20))

      expect(tally(batch)).to(eq(quotas.except("leak_k2").merge("tw_kept" => 9)))
    end

    it "prefers the same set over a fuller group in the other set" do
      (1..8).each { |n| rate(participant, "origin_tw-#{n}") }

      batch = assign(from: research_group_items("origin_cn" => 20, "tw_kept" => 40))

      expect(tally(batch)).to(eq(quotas.except("origin_tw").merge("origin_cn" => 4)))
    end

    it "crosses into the other set once its own set has nothing left" do
      (1..8).each { |n| rate(participant, "origin_tw-#{n}") }

      batch = assign(from: research_group_items("origin_cn" => 3, "tw_kept" => 40))

      expect(tally(batch)).to(eq(quotas.except("origin_tw").merge("origin_cn" => 3, "tw_kept" => 5)))
    end

    it "orders each group by the participant's age group first" do
      young = create(:research_participant, background: {"age" => "18-24"})
      (1..6).each { |n| rate(young, "origin_tw-#{n}") }

      expect(keys(assign(from: research_group_items)).grep(/\Aorigin_tw-/)).to(
        contain_exactly("origin_tw-7", "origin_tw-8")
      )
    end

    it "gives the client only the key and the text" do
      payload = assign(from: research_group_items).to_client

      expect(payload[:items].map(&:keys).uniq).to(eq([%i[key text]]))
      expect(payload.to_json).not_to(include("\"group\"", "\"set\"", "\"expect\"", "\"web\""))
    end
  end

  context("when the sentences carry no group yet") do
    it "falls back to the set quotas" do
      expect(assign.items.reject(&:check?).map(&:set).tally).to(eq(described_class::QUOTAS.dig("tw", :set)))
    end
  end

  it "fills from the other set when one runs short" do
    batch = assign(from: research_items(origin: 2, web: 40))

    expect(batch.items.map(&:set).tally).to(eq("origin" => 2, "web" => 26, nil => 2))
  end

  it "fills from the other set when the participant has rated most of one" do
    web(*1..35).each { |key| rate(participant, key) }

    expect(assign.items.map(&:set).tally).to(eq("origin" => 23, "web" => 5, nil => 2))
  end

  context("with a Mainland participant") do
    let(:mainland) { create(:research_participant, :mainland) }
    let(:quotas) { described_class::QUOTAS.dig("cn", :group) }

    def tally(batch) = batch.items.reject(&:check?).map(&:group).tally

    it "deals each Mainland group its quota plus one check of each kind, never on the first page" do
      10.times do |seed|
        batch = assign(mainland, seed:, from: research_cn_items)
        checks = batch.items.each_index.select { |index| batch.items[index].check? }

        expect(tally(batch)).to(eq(quotas))
        expect(batch.items.length).to(eq(30))
        expect(batch.items.filter_map(&:expect)).to(contain_exactly("tw", "cn"))
        expect(checks).to(all(be >= described_class::PAGE))
      end
    end

    it "fills an exhausted Mainland group from the same set before crossing over" do
      (1..8).each { |n| rate(mainland, "origin_tw-#{n}") }

      batch = assign(mainland, from: research_cn_items)

      expect(tally(batch)).to(eq(quotas.except("origin_tw").merge("origin_cn" => 4)))
    end

    it "counts only ratings from its own edition when choosing what is least rated" do
      (1..13).each { |n| rate(create(:research_participant, :mainland), "tw_lost-#{n}") }
      (14..20).each { |n| rate(create(:research_participant), "tw_lost-#{n}") }

      dealt = keys(assign(mainland, from: research_cn_items)).grep(/\Atw_lost-/)

      expect(dealt).to(match_array((14..20).map { |n| "tw_lost-#{n}" }))
    end

    it "takes its items from the Mainland set by default" do
      allow(Research::Items).to(receive(:current).with("cn").and_return(research_cn_items))

      expect(described_class.new(mainland).call.items.map(&:text).join).to(include("这是"))
    end
  end

  it "numbers the batch after the ones already finished" do
    participant.update!(batches_done: 2)

    expect(assign.number).to(eq(3))
  end

  it "never deals a sentence the participant has already rated" do
    rated = origin(*1..30) + web(*1..30)
    rated.each { |key| rate(participant, key) }

    batch = assign

    expect(keys(batch) & rated).to(be_empty)
    expect(regular(batch).length).to(eq(20))
  end

  it "prefers checks the participant has not seen yet" do
    (1..5).each { |n| rate(participant, "check-tw-#{n}") }

    expect(keys(assign)).to(include("check-tw-6"))
  end

  it "fills the participant's age group first, then the least rated overall, within each set" do
    young = create(:research_participant, background: {"age" => "18-24"})
    older = create(:research_participant, background: {"age" => "50-54"})
    (origin(*1..38) + web(*1..30)).each { |key| rate(young, key) }
    (origin(*1..20) + web(*1..40)).each { |key| rate(older, key) }

    dealt = regular(assign)

    expect(dealt & origin(39, 40)).to(match_array(origin(39, 40)))
    expect(dealt.grep(/\Ao/) - origin(39, 40)).to(all(satisfy { |key| key.delete_prefix("o").to_i.between?(21, 38) }))
    expect(dealt.grep(/\Aw/)).to(include(*web(*31..40)))
    expect(dealt.grep(/\Aw/) - web(*31..40)).to(all(satisfy { |key| key.delete_prefix("w").to_i.between?(1, 30) }))
  end

  it "leaves out the checks once too few sentences remain for a page" do
    (origin(*1..39) + web(*1..38)).each { |key| rate(participant, key) }

    expect(keys(assign)).to(contain_exactly("o0040", "w0039", "w0040"))
  end

  it "hands back an empty batch when everything has been rated" do
    (origin(*1..40) + web(*1..40)).each { |key| rate(participant, key) }

    expect(assign.items).to(be_empty)
    expect(assign.to_client).to(eq(batch: 1, items: []))
  end

  it "gives the client the text and the key, never the set or what a check expects" do
    expect(assign.to_client[:items]).to(all(match(key: String, text: String)))
  end
end
