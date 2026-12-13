# frozen_string_literal: true

require "rails_helper"
require "rake"

RSpec.describe Research::Export do
  before(:all) { Rails.application.load_tasks unless Rake::Task.task_defined?("research:export") }

  it "prints one JSON line per participant with background, comment and ratings" do
    first = create(
      :research_participant,
      comment: "加油",
      batches_done: 1,
      source_code: "ptt",
      consented_at: Time.utc(2026, 12, 13, 8)
    )
    create(:research_participant, :mainland)
    create(:research_contact, name: "林小明", email: "ming@example.com", results: true)
    create(
      :research_rating,
      participant: first,
      item_key: "o0002",
      verdict: 1,
      marks: [0, 3],
      note: "怪",
      elapsed_ms: 900
    )
    create(:research_rating, participant: first, item_key: "check-tw-1", verdict: nil)

    out = StringIO.new
    described_class.new(io: out).call
    lines = out.string.lines.map { |line| JSON.parse(line) }

    expect(lines.length).to(eq(2))
    expect(lines.first).to(
      include(
        "edition" => "tw",
        "background" => {"age" => "25-29", "grew_up" => "臺北市", "china_stay" => "never"},
        "comment" => "加油",
        "batches_done" => 1,
        "source_code" => "ptt",
        "consented_at" => "2026-12-13T08:00:00Z"
      )
    )
    expect(lines.first["created_at"]).to(match(/\A\d{4}-\d\d-\d\dT/))
    expect(lines.first["ratings"].map { |rating| rating.except("updated_at") }).to(
      eq(
        [
          {"key" => "o0002", "verdict" => 1, "marks" => [0, 3], "note" => "怪", "elapsed_ms" => 900, "batch" => 1},
          {"key" => "check-tw-1", "verdict" => nil, "marks" => [], "note" => nil, "elapsed_ms" => nil, "batch" => 1}
        ]
      )
    )
    expect(lines.last).to(include("edition" => "cn", "ratings" => []))
    expect(out.string).not_to(include("林小明", "ming@example.com", "contact"))
  end

  it "prints the acknowledgment names and the result recipients, each from its own task" do
    create(:research_contact, name: "王大同", credit: true)
    create(:research_contact, name: "林小明", email: "ming@example.com", credit: true, results: true)
    create(:research_contact, name: nil, credit: false, email: "li@example.cn", results: true, edition: "cn")

    expect { Rake::Task["research:credits"].execute }.to(output("林小明\n王大同\n").to_stdout)
    expect { Rake::Task["research:recipients"].execute }.to(output("li@example.cn\nming@example.com\n").to_stdout)
  end

  it "runs as rake research:export on standard output" do
    create(:research_participant)

    expect { Rake::Task["research:export"].execute }.to(output(/"batches_done":0/).to_stdout)
  end
end
