# frozen_string_literal: true

require "rails_helper"

RSpec.describe Research::Items do
  it "tells the sets and the checks apart and finds any item by its opaque key" do
    items = research_items(origin: 2, web: 1)

    expect(items.regular.map { |item| [item.key, item.set] }).to(
      eq([%w[o0001 origin], %w[o0002 origin], %w[w0001 web]])
    )
    expect(items.checks("tw").length).to(eq(6))
    expect(items.checks("cn").map(&:expect).uniq).to(eq(["cn"]))
    expect(items["check-cn-1"]).to(be_check)
    expect(items[:w0001].set).to(eq("web"))
    expect(items["missing"]).to(be_nil)
    expect(items).not_to(be_grouped)
    expect(research_group_items).to(be_grouped)
  end

  it "reads each edition from its own file" do
    expect(described_class::FILES.transform_values(&:path)).to(
      eq(
        "tw" => AppData.path("research/sentences.json"),
        "cn" => AppData.path("research/sentences_cn.json")
      )
    )
    expect(described_class::FILES.keys).to(match_array(ResearchParticipant::EDITIONS))
  end

  ResearchParticipant::EDITIONS.each do |edition|
    file = described_class::FILES.fetch(edition)

    it "ships the #{edition} sentences in known groups, twelve short checks and unique keys", if: file.exist? do
      rows = JSON.parse(file.path.read)
      items = described_class.new(rows)
      quotas = Research::BatchAssigner::QUOTAS.fetch(edition)
      checks = items.checks("tw") + items.checks("cn")

      expect(items.regular).not_to(be_empty)
      expect(items.regular.map(&:set).uniq - quotas.fetch(:set).keys).to(be_empty)
      expect(items.regular.filter_map(&:group).uniq - Research::BatchAssigner::QUOTAS.dig("tw", :group).keys).to(
        be_empty
      )
      expect(rows.reject { |row| row.key?("expect") }.map { |row| row.keys.sort }.uniq).to(
        eq([%w[key set text]]).or(eq([%w[group key set text]]))
      )
      expect(rows.select { |row| row.key?("expect") }.map(&:keys).uniq).to(eq([%w[key text expect]]))
      expect(items.checks("tw").length).to(eq(6))
      expect(items.checks("cn").length).to(eq(6))
      expect(rows.map { |row| row["key"] }.uniq.length).to(eq(rows.length))
      expect(checks.map(&:text)).to(all(satisfy { |text| text.length.between?(10, 20) }))
      expect(rows.flat_map(&:keys)).not_to(include("truth", "han", "id"))

      participant = build_stubbed(:research_participant, edition:)
      allow(participant).to(receive(:ratings).and_return(ResearchRating.none))
      batch = Research::BatchAssigner.new(participant, items:).call
      expect(batch.items.reject(&:check?).map { |item| item.public_send(items.grouped? ? :group : :set) }.tally).to(
        eq(quotas.fetch(items.grouped? ? :group : :set))
      )
      expect(batch.items.length).to(eq(Research::BatchAssigner::SIZE))
    end
  end

  it(
    "keeps the Mainland keys those of the same Taiwan sentences",
    if: described_class::FILES.values.all?(&:exist?)
  ) do
    taiwan, mainland = %w[tw cn].map { |edition| JSON.parse(described_class::FILES.fetch(edition).path.read) }
    known = taiwan.index_by { |row| row["key"] }

    expect(mainland.map { |row| row["key"] } - known.keys).to(be_empty)
    expect(mainland.reject { |row| row.key?("expect") }.map { |row| row.slice("set", "group") }).to(
      eq(mainland.reject { |row| row.key?("expect") }.map { |row| known.fetch(row["key"]).slice("set", "group") })
    )
  end
end
