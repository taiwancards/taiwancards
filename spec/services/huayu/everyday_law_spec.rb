# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::EverydayLaw do
  it "shows every article on one topic page" do
    expect(described_class.by_topic.values.flatten.map(&:slug)).to(match_array(described_class.articles.map(&:slug)))
  end

  it "explains every article, form and phone in every language" do
    rows = described_class.articles + described_class.forms + described_class.phones

    expect(rows.map(&:meanings)).to(
      all(satisfy { |texts| Locales::STORED.all? { |key| texts[key].present? } })
    )
  end
end
