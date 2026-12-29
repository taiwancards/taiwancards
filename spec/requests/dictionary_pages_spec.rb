# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Dictionary pages" do
  let!(:xue) do
    create(
      :lexeme,
      :character,
      text: "學",
      readings: {"pinyin" => "xué", "zhuyin" => "ㄒㄩㄝˊ"},
      meanings: {"en" => "to learn", "ru" => "учиться"},
      data: {"cangjie" => "hbnd", "radical" => "子", "readings" => [{"pinyin" => "xué", "zhuyin" => "ㄒㄩㄝˊ"}]}
    )
  end

  let!(:word) do
    create(
      :lexeme,
      kind: :word,
      text: "學校",
      readings: {"pinyin" => "xuéxiào", "zhuyin" => "ㄒㄩㄝˊ ㄒㄧㄠˋ"},
      meanings: {"en" => "school", "ru" => "школа"},
      data: {
        "pos" => "N",
        "etymology_text" => "A compound of study and comparison.",
        "register_mix" => [0.6, 0.2, nil, 0.1, 0.05, 0.05, nil]
      }
    )
  end

  let(:source) do
    ContentSource.find_by(slug: "corpus") ||
      ContentSource.create!(
        slug: "corpus",
        license_commercial: true,
        name: "Corpus",
        register: :colloquial,
        enabled: true,
        enabled_for_admins: true,
        attribution: "Corpus."
      )
  end

  let!(:sentence) do
    create(
      :lexeme,
      kind: :sentence,
      text: "我去學校。",
      meanings: {"en" => "I go to school.", "ru" => "Я иду в школу."},
      data: {"segments" => %w[我 去 學校 。], "register_mix" => [0.7, 0.1, nil, 0.1, 0.05, 0.05, nil]},
      score: 5,
      content_sources: [source]
    )
  end

  before { LexemeLink.create!(parent: word, child: xue, position: 0, reading: "xué") }

  it "leads from the label of a separable verb to its grammar topic, and from no other label" do
    create(:lexeme, kind: :word, text: "見面", meanings: {"en" => "to meet"}, data: {"pos" => "V-sep/N"})

    get("/dict/#{CGI.escape("見面")}")
    page = response.parsed_body
    expect(page.css("header a[href='/en/grammar/separable-verbs']").map(&:text)).to(include("separable verb"))
    expect(page.css("header a").map(&:text)).not_to(include("noun"))
    expect(page.at_css("main header").text).to(include("noun"))

    get("/dict/#{CGI.escape("學校")}")
    expect(response.body).not_to(include("/grammar/separable-verbs"))
  end

  it "shows every page in full, with no switch to trim it" do
    get("/dict/#{CGI.escape("學校")}")

    expect(response.body).to(include(I18n.t("words.register_mix"), I18n.t("words.etymology")))
    expect(response.body).not_to(include("/prefs/detail"))
  end

  describe "the word page" do
    it "shows meanings, part of speech and characters" do
      get("/dict/#{CGI.escape("學校")}")

      expect(response).to(have_http_status(:ok))
      expect(response.body).to(include("школа").or(include("school")))
      expect(response.body).to(include(I18n.t("pos.tocfl.n")))
      expect(response.body).to(include(I18n.t("words.characters")))
    end

    it "translates the example sentences" do
      SentenceWord.create!(lexeme: word, sentence_id: sentence.id, gdex: 500)
      get("/dict/#{CGI.escape("學校")}")

      expect(response.body).to(include("I go to school.").or(include("Я иду в школу.")))
    end

    it "ranks the register bars from the widest share down and leaves the missing ones last" do
      word.update!(data: word.data.merge("register_mix" => [0.1, 0.5, nil, 0.3, 0.05, 0.05, nil], "register_n" => 40))
      get("/dict/#{CGI.escape("學校")}")

      section = response.parsed_body
        .css("section")
        .find { |node| node.at_css("h2")&.text&.strip == I18n.t("words.register_mix") }
      labels = section.css("[title]").map { |node| node["title"].split(":").first }

      expect(labels).to(
        eq(
          %w[literary official colloquial academic internet publicistic subtitles].map { |style|
            I18n.t("admin.sources.registers.#{style}")
          }
        )
      )
    end

    it "keeps every example sentence inside a single card instead of splitting the link" do
      SentenceWord.create!(lexeme: word, sentence_id: sentence.id, gdex: 500)
      get("/dict/#{CGI.escape("學校")}")

      links = response.parsed_body.css("a[href='#{sentence_path(sentence)}']")

      expect(links.size).to(eq(1))
      expect(links.first.parent.text).to(include(sentence.text))
    end
  end

  describe "the character page" do
    it "groups the words by reading and shows the input codes" do
      get("/characters/#{CGI.escape("學")}")

      expect(response.body).to(include(I18n.t("characters.words")))
      expect(response.body).to(include(">hbnd<"))
    end

    it "puts the stroke practice above the etymology" do
      get("/characters/#{CGI.escape("學")}")

      writer = response.body.index(I18n.t("characters.stroke_order"))
      origin = response.body.index(I18n.t("characters.etymology"))
      expect(writer).to(be < origin) if writer && origin
    end
  end

  describe "the radical page" do
    before do
      create(:lexeme, kind: :radical, text: "子", meanings: {"en" => "child"}, data: {"number" => 39})
      xue.update!(data: xue.data.merge("radical_number" => 39))
    end

    it "shows the whole character grid" do
      get("/radicals/#{CGI.escape("子")}")

      expect(response).to(have_http_status(:ok))
      expect(response.body).to(include("學"))
    end
  end

  describe "the sentence page" do
    it "translates the sentence and every character" do
      get("/sentences/#{sentence.to_param}")

      expect(response).to(have_http_status(:ok))
      expect(response.body).to(include("I go to school.").or(include("Я иду в школу.")))
      expect(response.body).to(include("to learn").or(include("учиться")))
    end

    it "credits the agency in small print only where the source asks for it" do
      SentenceProfile.create!(lexeme: sentence, source_ids: [source.id])
      get("/sentences/#{sentence.to_param}")
      expect(response.parsed_body.css("main a[target='_blank']").map(&:text)).not_to(include(source.name))

      source.update!(slug: "mnd_safety_guide", name: "國防部《臺灣全民安全指引》", url: "https://prepare.mnd.gov.tw/")
      get("/sentences/#{sentence.to_param}")
      credit = response.parsed_body.at_css("main a[href='https://prepare.mnd.gov.tw/']")
      expect(credit.text).to(eq("國防部《臺灣全民安全指引》"))
      expect(credit["class"]).to(include("text-[0.625rem]"))
    end

    it "sends an old numeric link to the public identifier" do
      get("/sentences/#{sentence.id}")

      expect(response).to(redirect_to(sentence_path(sentence)))
      expect(response).to(have_http_status(:moved_permanently))
    end

    it "answers a made-up identifier with a plain 404" do
      get("/sentences/019f0000-0000-7000-8000-000000000000")

      expect(response).to(have_http_status(:not_found))
      expect(response.body).to(include(I18n.t("sentences.missing_title")))
    end

    it "answers a nonsense identifier with a 404 rather than an error" do
      get("/sentences/99999999")

      expect(response).to(have_http_status(:not_found))
    end
  end
end
