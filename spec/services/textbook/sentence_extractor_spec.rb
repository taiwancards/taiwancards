# frozen_string_literal: true

require "rails_helper"

RSpec.describe Textbook::SentenceExtractor do
  def phrases(*items)
    html = "<ul>#{items.map { |item| "<li>#{item}</li>" }.join}</ul>"
    lesson = instance_double(TextbookLesson, summary_html: html, summary_html_ru: nil)
    described_class.new.call(lesson).pluck("traditional")
  end

  it "takes a sentence with its translation" do
    expect(phrases("我才學了三個月。 — I’ve only been studying for three months.")).to(eq(["我才學了三個月。"]))
  end

  it "leaves out patterns with choices, gaps and wrong examples" do
    expect(
      phrases("右轉/左轉 — turn right/left", "我的專業是___。 — My major is ___.", "✗ 不得了熱鬧 — incorrect placement")
    ).to(be_empty)
  end

  it "keeps the pause of a dash, the hyphen and the middle dot" do
    expect(
      phrases("別拐彎抹角了——我能接受真相。— Stop beating around the bush.", "你忍得住嗎？——我忍不住。 — Can you stand it? I can’t.",
              "看到7-11再右轉 — turn right at the 7-Eleven")
    ).to(eq(["別拐彎抹角了，我能接受真相。", "你忍得住嗎？我忍不住。", "看到7-11再右轉"]))
  end
end
