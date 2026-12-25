# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Sex, dating and LGBT vocabulary" do
  let(:path) { Rails.root.join("tmp/intimate_vocabulary_spec_#{SecureRandom.hex(4)}.json") }

  let(:rows) {
    [
      entry("約砲", "yuēpào", "(slang) to hook up", "variants" => %w[約炮], "tailo" => "iok-phàu"),
      entry("打手槍", "dǎ shǒuqiāng", "(vulgar) to jerk off", "register" => "vulgar"),
      entry("死甲甲", "sǐ jiǎjiǎ", "(insulting) faggot", "domain" => "lgbt", "insult" => true),
      entry("零號", "línghào", "(gay slang) a bottom", "domain" => "lgbt", "variants" => %w[0號]),
      entry("公車", "gōngchē", "(insulting) a slut", "homonym" => true, "insult" => true),
      entry("珍奶", "zhēnnǎi", "bubble tea", "domain" => "drinks"),
      entry(
        "砲友短",
        "pàoyǒu duǎn",
        "(slang) a hookup",
        "full" => "砲友完整",
        "full_pinyin" => "pàoyǒu wánzhěng"
      )
    ]
  }

  before do
    create(
      :lexeme,
      kind: :word,
      text: "公車",
      readings: {"pinyin" => "gōngchē", "zhuyin" => "ㄍㄨㄥ ㄔㄜ"},
      meanings: {"en" => "city bus"},
      sources: ["TBCL 1"]
    )
    path.write(rows.to_json)
    Huayu::TaiwanEverydayImporter.new(path:).call
    allow(AppData).to(receive(:path).and_call_original)
    allow(AppData).to(receive(:path).with(Huayu::VariantForms::CURATED).and_return(path))
    Huayu::VariantForms.reset!
  end

  after do
    path.delete if path.exist?
    Huayu::VariantForms.reset!
  end

  def entry(text, pinyin, gloss, extra = {})
    {
      "text" => text,
      "pinyin" => pinyin,
      "en" => gloss,
      "origin" => "taiwanese-mandarin",
      "register" => "casual",
      "domain" => "intimacy",
      "tier" => 1
    }.merge(extra)
  end

  def labels(text)
    get(dict_entry_path(text:))
    expect(response).to(have_http_status(:ok))
    Nokogiri::HTML5(response.body).css("span.bg-muted.rounded-full").map { |node| node.text.strip }
  end

  def texts(scope) = scope.where(text: rows.pluck("text") + %w[砲友完整]).pluck(:text)

  it "puts the two groups last on the everyday page and names no intimate word there" do
    get(everyday_path)

    areas = Nokogiri::HTML5(response.body).css("a[href*='area=']").map { |link| link["href"][/area=(\w+)/, 1] }
    expect(areas.last(2)).to(eq(%w[intimacy lgbt]))
    expect(response.body).to(include("零號"))
    expect(response.body).not_to(include("約砲"))
    expect(response.body).not_to(include("打手槍"))
  end

  it "opens each group and names it in every language" do
    post(age_confirmation_path)
    get(everyday_path(area: "intimacy"))
    expect(response.body).to(include("約砲", "打手槍", I18n.t("everyday.domains.intimacy")))

    names = I18n.available_locales.map { |locale| I18n.t("everyday.domains.intimacy", locale:) }
    expect(names.uniq.size).to(eq(I18n.available_locales.size))
  end

  it "labels slang, vulgar and insulting words and their topic on the dictionary page" do
    intimacy = I18n.t("everyday.domains.intimacy")

    expect(labels("約砲")).to(include(I18n.t("everyday.registers.slang"), intimacy))
    expect(labels("打手槍")).to(include(I18n.t("everyday.registers.vulgar"), intimacy))
    expect(labels("死甲甲")).to(include(I18n.t("everyday.registers.insult"), I18n.t("everyday.domains.lgbt")))
    expect(labels("公車")).to(include(I18n.t("everyday.registers.insult"), intimacy))
    expect(labels("砲友完整")).to(include(I18n.t("everyday.registers.slang"), intimacy))
    expect(labels("珍奶")).to(include(I18n.t("everyday.registers.casual")))
    expect(labels("珍奶")).not_to(include(intimacy))
  end

  it "finds a word by any of its spellings, by reading and by Tâi-lô, and opens it from each spelling" do
    search = Lexemes::Search.new(user: nil)

    %w[約砲 約炮 yuepao iokphau].each do |query|
      expect(search.call(query).results.map { |row| row.lexeme.text }).to(include("約砲"), query)
    end

    expect(search.call("0號").results.first.lexeme.text).to(eq("零號"))

    get(dict_entry_path(text: "約炮"))
    expect(response).to(redirect_to(dict_entry_path(text: "約砲")))
    get(dict_entry_path(text: "0號"))
    expect(response).to(redirect_to(dict_entry_path(text: "零號")))
  end

  it "keeps intimate, vulgar and insulting words out of what comes unprompted, but not the ordinary homonym" do
    expect(texts(Lexeme.unprompted)).to(match_array(%w[零號 公車 珍奶]))
  end

  it "never deals them in a daily sitting, a cram or the curated collection" do
    user = sign_in(create(:user, prefs: {"level" => "1"}))
    Current.user = user
    cards = Study::CardSet.new(user:)
    collection = Collection.find_by!(kind: :everyday)
    ids = cards.sitting(mode: "daily").map { |token| token.to_i } +
      cards.select(mode: "cram", size: 50) +
      cards.select(mode: "collection", collection:)

    expect(texts(Lexeme.where(id: ids))).to(match_array(%w[零號 公車 珍奶]))
  end

  it "never marks them known, sorts them or offers them for writing, typing and pronunciation" do
    user = sign_in(create(:user, prefs: {"level" => "1"}))
    word = Lexeme.find_by!(text: "約砲")
    word.update!(data: word.data.merge("freq_rank" => 1))
    Placement::Seeder.new(user).call(1)
    expect(texts(Lexeme.where(id: LexemeMemory.owned_by(user).select(:lexeme_id)))).not_to(include("約砲"))

    [triage_path(kind: "word"), practice_typing_path(mode: "pinyin"), writing_path, pronunciation_path].each do |page|
      get(page)
      expect(response).to(have_http_status(:ok), page)
      expect(response.body).not_to(include("約砲"), page)
      expect(response.body).not_to(include("打手槍"), page)
    end
  end

  it "studies them from the learner's own deck" do
    user = sign_in(create(:user))
    Current.user = user
    lexeme = Lexeme.find_by!(text: "約砲")
    deck = Collections::DeskBuilder.new(user:).call(lexeme_ids: [lexeme.id], name: "Mine")

    served = Study::CardSet.new(user:).sitting(mode: "desk", collection: deck).map(&:to_i)

    expect(served).to(include(lexeme.id))
    expect(Pronunciation::Queue.offered(deck)).to(include(lexeme))
  end

  it "drops the insult mark when the entry loses it" do
    path.write(rows.map { |row| row.except("insult") }.to_json)
    Huayu::TaiwanEverydayImporter.new(path:).call

    expect(Lexeme.find_by!(text: "死甲甲").data).not_to(have_key("insult"))
    expect(Lexeme.find_by!(text: "公車").page_insult?).to(be(false))
  end
end
