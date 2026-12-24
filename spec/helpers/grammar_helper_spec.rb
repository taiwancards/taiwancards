# frozen_string_literal: true

require "rails_helper"

RSpec.describe GrammarHelper do
  let(:lesson) { Data.define(:head, :titles) { def title(locale) = titles[locale.to_s] } }

  def chip(title, locale) = helper.grammar_chip(lesson.new(head: "的", titles: {locale => title}), locale)

  it "splits a chip title on the em dash" do
    expect(chip("的 — possession", "en")).to(eq(["的", "possession"]))
  end

  it "splits a German chip title on the en dash" do
    expect(chip("的 – Besitz", "de")).to(eq(["的", "Besitz"]))
  end

  it "keeps a hyphenated title whole and labels it with the head" do
    expect(chip("Ja-Nein-Fragen", "de")).to(eq(["的", "Ja-Nein-Fragen"]))
  end

  it "quotes a German gloss with German quotation marks" do
    expect(helper.grammar_quote("„Ich trinke Tee.“", "de")).to(include("„Ich trinke Tee.“"))
    expect(helper.grammar_quote("I drink tea.", "de")).to(include("„I drink tea.“"))
  end

  it "quotes an Indonesian gloss with curly double quotation marks" do
    expect(helper.grammar_quote("Saya minum teh.", "id")).to(include("“Saya minum teh.”"))
  end

  it "keeps a short reading on one line and lets a long one wrap" do
    spoken = -> (size) { double(reading: {"zhuyin" => Array.new(size, "ㄕˋ").join(" ")}) }

    expect(helper.grammar_reading("是", spoken.call(6))).to(include("class=\"reading\""))
    expect(helper.grammar_reading("是", spoken.call(7))).to(include("class=\"reading reading-long\""))
  end

  it "recognizes a German gloss beside a Chinese example" do
    blocks = helper.send(:grammar_blocks, "Zum Beispiel: 我喜歡喝茶 — „Ich trinke gern Tee.“")

    expect(blocks).to(include([:example, "我喜歡喝茶", "„Ich trinke gern Tee.“"]))
  end

  it "leaves an example inside brackets in its sentence and sets the others apart" do
    text = "Es heißt fertig (z. B. 我去了日本 — „Ich war in Japan“). Zum Beispiel: 我喜歡喝茶 — „Ich trinke gern Tee.“"

    expect(helper.send(:grammar_blocks, text)).to(
      eq(
        [
          [:prose, "Es heißt fertig (z. B. 我去了日本 — „Ich war in Japan“). Zum Beispiel:"],
          [:example, "我喜歡喝茶", "„Ich trinke gern Tee.“"]
        ]
      )
    )
  end

  it "leaves a bare example inside nested full-width brackets in its sentence" do
    text = "済んだと言います（我去了日本（昨年））。次は 我去過日本"

    expect(helper.send(:grammar_blocks, text)).to(
      eq(
        [
          [:prose, "済んだと言います（我去了日本（昨年））。次は"],
          [:example, "我去過日本", nil]
        ]
      )
    )
  end
end
