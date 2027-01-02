# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::WordClipBuilder do
  subject(:builder) { described_class.new(words: [], out: Pathname(Dir.mktmpdir), log: StringIO.new) }

  def source(text, segments = nil)
    lexeme = segments && build(:lexeme, kind: :sentence, text:, data: {"segments" => segments})
    described_class::Source.new(text:, path: "#{text}.wav", lexeme:)
  end

  it "prefers the word said on its own, then as a whole word at the end of a phrase" do
    allow(builder).to(
      receive(:sources).and_return(
        [
          source("謝謝國文老師", %w[謝謝 國文 老師]),
          source("淑芬加一謝謝", %w[淑芬 加一 謝謝]),
          source("謝謝"),
          source("多謝謝你", %w[多謝 謝你])
        ]
      )
    )

    expect(builder.send(:sources_for, "謝謝").map(&:text)).to(
      eq(%w[謝謝 淑芬加一謝謝 謝謝國文老師 多謝謝你])
    )
  end

  describe "tone sandhi" do
    let(:backend) { instance_double(Pronunciation::AcousticBackend) }
    let(:judged) { described_class.new(words: [], out: Pathname(Dir.mktmpdir), log: StringIO.new, backend:) }
    let(:rows) { Huayu::TextReading.rows("你好", "nǐ hǎo") }
    let(:wav) { File.join(Dir.mktmpdir, "nihao.wav").tap { |path| File.write(path, "riff") } }

    before { allow(judged).to(receive(:padded)) { |path| path } }

    def heard(*tones)
      syllables = tones.map { |score| {"level" => "green", "cells" => {"tone" => {"score" => score}}} }
      {"overall" => 93, "syllables" => syllables}
    end

    def hearing(sandhi:, plain:)
      allow(backend).to(receive(:grade)) { |syllables:, **| syllables.first["key"] == "ni2" ? sandhi : plain }
    end

    it "keeps a recording only when the shifted tone fits clearly better than the dictionary tone" do
      hearing(sandhi: heard(97, 98), plain: heard(97, 98))
      expect(judged.send(:grade, "你好", rows, wav, "你好", "cv-1.mp3")).to(be_nil)

      hearing(sandhi: heard(94, 98), plain: heard(33, 98))
      expect(judged.send(:grade, "你好", rows, wav, "你好", "cv-1.mp3")).to(
        have_attributes(score: 93, sentence: "你好")
      )
    end

    it "grades a word without sandhi once" do
      plain = Huayu::TextReading.rows("謝謝", "xiè xie")
      allow(backend).to(receive(:grade).and_return(heard(96, 95)))

      expect(judged.send(:grade, "謝謝", plain, wav, "謝謝", "cv-2.mp3")).to(have_attributes(score: 93))
      expect(backend).to(have_received(:grade).once)
    end
  end

  describe "the choice between recordings" do
    def cut(**)
      described_class::Cut.new(
        word: "好吃",
        sentence: "很好吃",
        score: 90,
        pace: 300,
        clean_db: 50,
        joint: false,
        onset_db: -20,
        wav: "a.wav",
        source: "a.mp3",
        **
      )
    end

    it "prefers calm, clean words from the end of a sentence to a higher score" do
      calm = cut

      expect(calm.rank).to(be > cut(score: 97, pace: 180).rank)
      expect(calm.rank).to(be > cut(score: 97, joint: true).rank)
      expect(calm.rank).to(be > cut(score: 97, onset_db: -1).rank)
      expect(calm.rank).to(be > cut(score: 97, clean_db: 20).rank)
      expect(calm.rank).to(be < cut(score: 97).rank)
    end
  end

  it "publishes the best recording in which the recognizer hears the word" do
    listener = instance_double(Huayu::WordListener)
    chosen = described_class.new(words: [], out: Pathname(Dir.mktmpdir), log: StringIO.new, listener:)
    allow(chosen).to(receive(:render), &:itself)
    allow(listener).to(receive(:heard)) { |_word, paths| paths & %w[second third] }

    expect(chosen.send(:recognized, "什麼", %w[first second third])).to(eq(%w[second second]))
    expect(chosen.send(:recognized, "什麼", %w[first])).to(be_nil)
  end

  it "takes a rising pitch as proof of a changed third tone" do
    row = {"tone" => 2}

    expect(builder.send(:rises?, {"contour" => {"curve" => [-2.7, -2.8, -2.0, -1.1, -0.4, 0.5, 0.7]}},
                        row)).to(be(true))
    expect(builder.send(:rises?, {"contour" => {"curve" => [-2.7, -2.8, -2.9, -2.8, -2.7, -2.8, -2.6]}},
                        row)).to(be(false))
    expect(builder.send(:rises?, nil, row)).to(be(false))
  end

  it "reads the recordings of a downloaded release that hold the word" do
    release = Pathname(Dir.mktmpdir)
    FileUtils.mkdir_p(release.join("clips"))
    release.join("clips", "a.mp3").write("a")
    release.join("validated.tsv").write("client_id\tpath\tsentence\n1\ta.mp3\t這個很好吃。\n2\tb.mp3\t好吃\n3\ta.mp3\t早安\n")
    chosen = described_class.new(words: ["好吃"], release:, out: release, log: StringIO.new, backend: nil)

    expect(chosen.send(:sources_for, "好吃").map(&:text)).to(eq(["這個很好吃"]))
  end

  it "cuts a word inside a phrase exactly at its neighbors and pads only the free edges" do
    spans = [[0, 200], [210, 400], [410, 600], [610, 800]]

    expect(builder.send(:window, spans, 1, 2)).to(eq([200, 600]))
    expect(builder.send(:window, spans, 2, 3)).to(eq([400, 800 + described_class::PAD_AFTER_MS]))
    expect(builder.send(:window, spans, 0, 1)).to(eq([0, 400]))
  end
end
