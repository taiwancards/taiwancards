# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::ParticleImporter do
  let(:path) { Rails.root.join("tmp/particle_importer_spec_#{Process.pid}.json") }

  after { FileUtils.rm_f(path) }

  def entry(examples:, senses: [{"key" => "la_news", "title_en" => "News", "gist_en" => "announces"}])
    {
      "text" => "啦",
      "pinyin" => "la",
      "zhuyin" => "˙ㄌㄚ",
      "rank" => 1,
      "corpus" => 10,
      "family" => "taiwan",
      "summary_en" => "announces news",
      "senses" => senses,
      "examples" => examples
    }
  end

  def import(*entries)
    path.write(JSON.generate(entries))
    described_class.new(path:).call
  end

  it "keeps the senses and ties a pool example to the sentence it shows" do
    sentence = create(:lexeme, :sentence, text: "預演開始啦")

    import(
      entry(
        examples: [
          {
            "sentence" => "預演開始啦",
            "zh" => "預演開始啦！",
            "sense" => "la_news",
            "en" => "It's starting!"
          }
        ]
      )
    )

    particle = Lexeme.find_by!(kind: :particle, text: "啦")
    expect(particle.data["senses"].map { |row| row["key"] }).to(eq(%w[la_news]))
    expect(particle.data["examples"].first["sentence_id"]).to(eq(sentence.public_id))
  end

  it "stores the spellings with their lookup forms and keeps a particle off lessons that only share its character" do
    import(
      entry(examples: []).merge(
        "by_head" => false,
        "variants" => [
          {"text" => "喇", "write" => false, "chat" => true, "where_en" => "PTT"},
          {"text" => "丫 / 吖", "forms" => %w[丫 吖], "write" => false, "chat" => false, "where_en" => "comments"}
        ]
      )
    )

    particle = Lexeme.find_by!(kind: :particle, text: "啦")
    expect(particle.data["by_head"]).to(be(false))
    expect(particle.data["variants"].map { |row| row["where_en"] }).to(eq(%w[PTT comments]))
    expect(Zhuci::Finder.call("吖")).to(eq(particle))
    expect(Zhuci::Finder.call("喇")).to(eq(particle))
    expect(Zhuci::Finder.for_heads(%w[啦])).to(be_empty)
  end

  it "refuses the whole file when an example points at a sentence the pool does not serve" do
    create(:lexeme, kind: :particle, text: "喔", data: {"rank" => 1})

    expect {
      import(
        entry(
          examples: [{"sentence" => "沒有這句話", "zh" => "沒有這句話！", "sense" => "la_news", "en" => "-"}]
        )
      )
    }
      .to(raise_error(described_class::Invalid, /沒有這句話/))
    expect(Lexeme.where(kind: :particle).pluck(:text)).to(eq(%w[喔]))
  end

  it "refuses a rejected sentence and an example filed under a sense the entry does not have" do
    create(:lexeme, :sentence, text: "預演開始啦")
    allow(Huayu::SentenceRejectStore).to(receive(:texts).and_return(Set["預演開始啦"]))

    expect {
      import(
        entry(
          examples: [
            {"sentence" => "預演開始啦", "zh" => "預演開始啦！", "sense" => "la_news", "en" => "-"},
            {"zh" => "來啦！", "sense" => "la_urge", "en" => "Coming!"}
          ]
        )
      )
    }
      .to(raise_error(described_class::Invalid, /預演開始啦 is missing, hidden or rejected.*no sense "la_urge"/m))
  end

  it "refuses an example placed anywhere but first or last in its use" do
    expect {
      import(entry(examples: [{"zh" => "來啦！", "sense" => "la_news", "en" => "Coming!", "place" => "top"}]))
    }
      .to(raise_error(described_class::Invalid, /來啦！: no place "top"/))
  end
end
