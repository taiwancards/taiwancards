# frozen_string_literal: true

require "rails_helper"

RSpec.describe "The twfilter overlay" do
  let(:overlay) { Pathname(AppData.path("huayu/twfilter")) }

  before do
    Huayu::ChinaGuard.reset!
    Huayu::TextGate.reset!
  end

  after do
    Huayu::ChinaGuard.reset!
    Huayu::TextGate.reset!
  end

  it "is the overlay the gem reads, and names only tables the gem has" do
    expect(TWFilter::Tables.overlay).to(eq(overlay))
    expect(TWFilter.provenance).to(include(overlay: overlay.to_s))
  end

  it "admits every rare character the MOE chart encodes as a compatibility ideograph" do
    compatibility = TWFilter::Tables.rows("moe_rare.txt").reject { |char| char.unicode_normalize(:nfc) == char }

    expect(compatibility).not_to(be_empty)
    compatibility.each do |char|
      expect(Huayu::TextGate.call(char)).to(be_ok, format("expected U+%X to pass", char.ord))
    end
  end

  describe "erhua the gem leaves to native corpus text" do
    sentences = {
      "哪兒" => "你要去哪兒？",
      "這兒" => "我在這兒等你。",
      "那兒" => "書在那兒。",
      "塊兒" => "我們一塊兒去吧。",
      "待會兒" => "我待會兒再打給你。",
      "花兒" => "花兒都開了。",
      "味兒" => "這個湯有味兒。",
      "頭兒" => "他是我們的頭兒。",
      "鳥兒" => "鳥兒在樹上唱歌。",
      "當兒" => "說話的當兒，雨停了。"
    }

    it "rejects each form in a sentence" do
      sentences.each do |form, sentence|
        verdict = Huayu::TextGate.call(sentence)
        expect(verdict.reason).to(eq(:china), "expected #{sentence} to be rejected")
        expect(verdict.offender).to(eq(form))
      end
    end

    it "rejects each form as a word" do
      sentences.each_key do |form|
        expect(Huayu::ChinaGuard.offender("一#{form}")).to(eq(form), "expected 一#{form} to be flagged")
      end
    end

    it "keeps every listed form in force" do
      listed = overlay.join("erhua.add.txt").each_line.map(&:chomp).reject(&:empty?)
      expect(listed.size).to(be > 800)
      expect(TWFilter::Checks::Erhua.forms).to(include(*listed))
    end

    it "rejects every pointer entry and passes the Taiwan forms it points to" do
      Huayu::WordPointerStore.read.each do |entry|
        expect(Huayu::ChinaGuard.offender(entry.text)).to(be_present, "expected #{entry.text} to be flagged")
        entry.equivalents.each do |base|
          expect(Huayu::ChinaGuard.offender(base)).to(be_nil, "expected #{base} to pass")
        end
      end
    end

    it "rejects a grammar note that offers 兒 as the alternative ending" do
      expect(Huayu::TextGate.call("郵局在哪（裡/兒）？").reason).to(eq(:china))
    end

    it "accepts 兒 that means a child or spells a name" do
      %w[
        他是混血兒。
        我把孩子送到託兒所。
        笛卡兒是哲學家。
        我們去鹿兒島玩。
        他是今天的幸運兒。
      ]
        .each do |sentence|
          expect(Huayu::TextGate.call(sentence)).to(be_ok, "expected #{sentence} to pass")
        end
    end
  end

  describe "the five pairs the gem moved to its soft band" do
    pairs = {
      "錄像" => "錄影",
      "複印" => "影印",
      "裏頭" => "裡頭",
      "身份證" => "身分證",
      "初中" => "國中"
    }
    sentences = {
      "錄像" => "這段錄像很清楚。",
      "複印" => "請幫我複印這份文件。",
      "裏頭" => "裏頭有人嗎？",
      "身份證" => "請出示身份證。",
      "初中" => "我初中的時候住在臺中。"
    }

    it "keeps them in the hard band with their Taiwan form" do
      pairs.each do |word, taiwan|
        expect(TWFilter::Checks::Lexicon.hard_terms[word]).to(eq(taiwan))
        expect(TWFilter::Checks::Lexicon.soft_terms).not_to(have_key(word))
      end
    end

    it "rejects them in a sentence and as a word" do
      sentences.each do |word, sentence|
        verdict = Huayu::TextGate.call(sentence)
        expect(verdict.reason).to(eq(:china), "expected #{sentence} to be rejected")
        expect(verdict.offender).to(eq(word))
        expect(Huayu::ChinaGuard.offender(word)).to(eq(word))
      end
    end

    it "does not let 身份證明 through, the spelling Taiwan writes 身分證明" do
      expect(Huayu::TextGate.call("請出示身份證明。").reason).to(eq(:china))
      expect(Huayu::TextGate.call("請出示身分證明。")).to(be_ok)
    end

    it "stores them as hard China markers" do
      Huayu::ChinaMarkerImporter.new(io: StringIO.new).call

      expect(ChinaMarker.hard.pluck(:word)).to(include(*pairs.keys))
      expect(ChinaMarker.soft.where(word: pairs.keys)).to(be_empty)
    ensure
      ChinaMarker.reset_cache!
    end

    it "reports drift until the stored markers match the twfilter tables" do
      importer = Huayu::ChinaMarkerImporter.new(io: StringIO.new)
      ChinaMarker.create!(word: "舊標記", band: :hard, active: true)
      expect(importer.drift?).to(be(true))

      importer.call

      expect(importer.drift?).to(be(false))
      expect(ChinaMarker.find_by(word: "舊標記").active).to(be(false))
    ensure
      ChinaMarker.reset_cache!
    end
  end
end
