# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::WordListener do
  subject(:listener) { described_class.new }

  def hearing(*texts, success: true)
    status = instance_double(Process::Status, success?: success)
    allow(Open3).to(receive(:capture3).and_return(["#{texts.to_json}\n", "no model\n", status]))
  end

  it "keeps only the recordings in which the word is recognized every time" do
    hearing(%w[沒有。 没有], %w[臺灣。 因此], %w[沒有 沒有用])

    expect(listener.heard("沒有", %w[a.mp3 b.mp3 c.mp3])).to(eq(["a.mp3"]))
  end

  it "accepts another spelling of the same sounds" do
    create(:lexeme, text: "她們", readings: {"pinyin" => "tāmen", "zhuyin" => "ㄊㄚ ˙ㄇㄣ"})
    create(:lexeme, text: "他們", readings: {"pinyin" => "tāmen", "zhuyin" => "ㄊㄚ ˙ㄇㄣ"})
    hearing(%w[他們 他們。])

    expect(listener.heard("她們", ["a.mp3"])).to(eq(["a.mp3"]))
  end

  it "stops when the recognizer does not run" do
    hearing(success: false)

    expect { listener.heard("什麼", ["a.mp3"]) }.to(raise_error(/no model/))
  end
end
