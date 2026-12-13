# frozen_string_literal: true

require "rails_helper"

RSpec.describe ResearchContact do
  def contact(**given) = described_class.from(given, edition: "tw")

  def errors_of(**given) = contact(**given).tap(&:validate).errors.attribute_names

  def refused(row)
    described_class.transaction(requires_new: true) { described_class.insert!(row) }
  rescue ActiveRecord::CheckViolation
    :refused
  end

  it "stands alone, with nothing that points back at a participant or a moment" do
    expect(described_class.column_names).to(
      contain_exactly("id", "name", "email", "credit", "results", "edition", "created_on")
    )
    expect(described_class.column_names.grep(/participant|_at\z|token/)).to(be_empty)
    expect(described_class.columns_hash.fetch("created_on").type).to(eq(:date))
    expect(described_class.columns_hash.fetch("id").type).to(eq(:uuid))
    expect(described_class.reflect_on_all_associations).to(be_empty)
    expect(ResearchParticipant.reflect_on_all_associations.map(&:klass)).not_to(include(described_class))
  end

  it "needs a name for the credits and a real address for the results" do
    expect(contact(name: "小明", credit: true)).to(be_valid)
    expect(contact(email: "ming@example.com", results: true)).to(be_valid)
    expect(errors_of(name: "", credit: true)).to(eq([:name]))
    expect(errors_of(email: "ming@", results: true)).to(eq([:email]))
    expect(errors_of(email: "", results: true)).to(eq([:email]))
    expect(errors_of(name: "小明", email: "ming@example.com")).to(eq([:base]))
  end

  it "keeps the limits and only what the ticked boxes use" do
    expect(contact(name: "名" * 100, credit: true)).to(be_valid)
    expect(contact(name: "名" * 101, credit: true)).not_to(be_valid)
    expect(contact(email: "#{"a" * 250}@b.cc", results: true)).not_to(be_valid)
    expect(contact(name: "小明", email: "ming@example.com", credit: true)).to(
      have_attributes(email: nil, name: "小明")
    )
    expect(contact(name: "小明", email: "ming@example.com", results: true)).to(have_attributes(name: nil))
    expect(contact(name: "小明", credit: "yes")).to(have_attributes(credit: false))
  end

  it "dates itself by the day alone" do
    travel_to(Time.zone.local(2026, 12, 24, 23, 59)) do
      expect(contact(name: "小明", credit: true).tap(&:save!).created_on).to(eq(Date.new(2026, 12, 24)))
    end
  end

  it "is refused by the database when it asks for nothing or lacks what it promises" do
    expect(refused({edition: "tw", created_on: Date.current})).to(eq(:refused))
    expect(refused({edition: "tw", credit: true, created_on: Date.current})).to(eq(:refused))
    expect(refused({edition: "tw", results: true, created_on: Date.current})).to(eq(:refused))
    expect(refused({edition: "hk", credit: true, name: "x", created_on: Date.current})).to(eq(:refused))
    expect(described_class.count).to(eq(0))
  end
end
