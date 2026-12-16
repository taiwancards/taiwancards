# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::MissingReadings do
  subject(:missing) { described_class.new(entries:, io: StringIO.new) }

  let(:reading) { {"pinyin" => "xǐyījīng", "zhuyin" => "ㄒㄧˇ ㄧ ㄐㄧㄥ"} }
  let(:entries) { [{"text" => "洗衣精", "kind" => "word", "readings" => [reading]}] }

  it "gives a reading to an entry without one and makes it findable" do
    lexeme = create(:lexeme, kind: :word, text: "洗衣精", readings: {})

    expect(missing).to(be_drift)
    missing.call

    expect(lexeme.reload.readings).to(eq(reading))
    expect(lexeme.data["readings"]).to(eq([reading]))
    expect(lexeme.search_text).to(include("xiyijing"))
    expect(described_class.new(entries:, io: StringIO.new)).not_to(be_drift)
  end

  it "never replaces a reading" do
    create(:lexeme, kind: :word, text: "洗衣精", readings: {"pinyin" => "x", "zhuyin" => "ㄒㄧ"})

    expect(missing).not_to(be_drift)
  end
end
