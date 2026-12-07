# frozen_string_literal: true

require "rails_helper"

RSpec.describe ContentSources::Importer do
  let(:path) { Rails.root.join("tmp/content_sources_spec.json") }

  before do
    path.write(JSON.generate([{"slug" => "kept", "name" => "Kept", "license_commercial" => false}]))
  end

  after { path.delete if path.exist? }

  it "removes a source the list no longer names" do
    ContentSource.create!(slug: "gone", name: "Gone")

    described_class.new(path:).call

    expect(ContentSource.pluck(:slug)).to(eq(["kept"]))
  end

  it "keeps an unlisted source that words still point to" do
    used = ContentSource.create!(slug: "used", name: "Used")
    LexemeContentSource.create!(lexeme: create(:lexeme), content_source: used)

    described_class.new(path:).call

    expect(ContentSource.pluck(:slug)).to(contain_exactly("kept", "used"))
  end
end
