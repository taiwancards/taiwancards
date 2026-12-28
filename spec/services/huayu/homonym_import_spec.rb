# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Homonym entries on curated pages" do
  let(:path) { Rails.root.join("tmp/homonym_import_spec_#{SecureRandom.hex(4)}.json") }

  after { path.delete if path.exist? }

  def station(extra = {})
    {
      "text" => "幸福",
      "pinyin" => "Xìngfú",
      "en" => "Xingfu (MRT station)",
      "ru" => "станция метро Xingfu",
      "origin" => "taiwanese-mandarin",
      "register" => "neutral",
      "domain" => "transport",
      "tag" => "環狀線",
      "lines" => {"環狀線" => 12},
      "lat" => 25.05,
      "lon" => 121.46,
      "note_en" => "A Circular line stop.",
      "tier" => 3
    }.merge(extra)
  end

  def everyday(*entries)
    path.write(entries.to_json)
    Huayu::TaiwanEverydayImporter.new(path:).call
  end

  def dictionary_word(text = "幸福", **attributes)
    create(
      :lexeme,
      kind: :word,
      text:,
      readings: {"pinyin" => "xìngfú", "zhuyin" => "ㄒㄧㄥˋ ㄈㄨˊ"},
      meanings: {"en" => "happiness", "ru" => "счастье"},
      sources: ["TBCL 4"],
      **attributes
    )
  end

  describe "the everyday page" do
    it "keeps the page gloss, reading and descriptive values apart when the entry says it is a homonym" do
      word = dictionary_word

      everyday(station("homonym" => true))

      word.reload
      expect(word.meanings).to(eq("en" => "happiness", "ru" => "счастье"))
      expect(word.readings["pinyin"]).to(eq("xìngfú"))
      expect(word.data.keys).not_to(include("taiwan_only", "register", "origin", "note", "tier", "facets"))
      expect(word.data).to(include("domain" => "transport", "lines" => {"環狀線" => 12}, "lat" => 25.05))
      expect(word.data["placements"]).to(eq([{"domain" => "transport", "tag" => "環狀線"}]))
      expect(word.page_meanings).to(include("en" => "Xingfu (MRT station)", "ru" => "станция метро Xingfu"))
      expect(word.page_readings).to(include("pinyin" => "Xìngfú"))
      expect(word.page_taiwan_only?).to(be(true))
      expect(word.page_note(:en)).to(eq("A Circular line stop."))
      expect(word.page_source).to(eq("Taiwan everyday"))
      expect(word.sources).to(include("TBCL 4", "Taiwan everyday"))
    end

    it "gives a new homonym the page's reading, so it never stands without one" do
      everyday(station("text" => "夯", "pinyin" => "hāng", "homonym" => true))

      word = Lexeme.find_by!(kind: :word, text: "夯")
      expect(word.readings["pinyin"]).to(eq("hāng"))
      expect(word.meanings).to(be_blank)
    end

    it "lets the page own the headline when the entry says it is the dictionary word itself" do
      word = dictionary_word

      everyday(station("homonym" => false))

      word.reload
      expect(word.meanings["en"]).to(eq("Xingfu (MRT station)"))
      expect(word.readings["pinyin"]).to(eq("Xìngfú"))
      expect(word.data["taiwan_only"]).to(be(true))
      expect(word.page_side?).to(be(false))
    end

    it "lets the page own a lexeme that is no dictionary word when the entry says nothing" do
      everyday(station)

      word = Lexeme.find_by!(kind: :word, text: "幸福")
      expect(word.meanings["en"]).to(eq("Xingfu (MRT station)"))
      expect(word.page_side?).to(be(false))
      expect(word.data["note"]).to(eq("en" => "A Circular line stop."))
    end

    it "treats an undecided entry on a dictionary word as a homonym" do
      word = dictionary_word

      everyday(station)

      expect(word.reload.meanings["en"]).to(eq("happiness"))
      expect(word.page_meaning(:en)).to(eq("Xingfu (MRT station)"))
    end

    it "counts a word that only the Ministry dictionary knows, through its senses, as a dictionary word" do
      word = create(:lexeme, kind: :word, text: "安康", meanings: {"en" => "safe and sound"}, sources: [])
      word.senses.create!(position: 0, gloss_zh: "安好健康。", meanings: {"en" => "safe and sound"})

      everyday(station("text" => "安康", "en" => "Ankang (MRT station)"))

      expect(word.reload.meanings["en"]).to(eq("safe and sound"))
      expect(word.page_meaning(:en)).to(eq("Ankang (MRT station)"))
    end

    it "takes an explicit decision over the sources" do
      word = create(:lexeme, kind: :word, text: "安康", meanings: {"en" => "old"}, sources: ["Taiwan everyday"])

      everyday(station("text" => "安康", "en" => "Ankang (MRT station)", "homonym" => true))

      expect(word.reload.meanings["en"]).to(eq("old"))
      expect(word.page_side?).to(be(true))
    end

    it "gives the headline back to the page when a homonym is reclassified as the same word" do
      word = dictionary_word
      everyday(station("homonym" => true))

      everyday(station("homonym" => false))

      expect(word.reload.page_side?).to(be(false))
      expect(word.meanings["en"]).to(eq("Xingfu (MRT station)"))
    end

    it "is idempotent" do
      dictionary_word
      everyday(station("homonym" => true))
      before = Lexeme.find_by!(text: "幸福").attributes.except("updated_at")

      everyday(station("homonym" => true))

      expect(Lexeme.find_by!(text: "幸福").attributes.except("updated_at")).to(eq(before))
    end

    it "fills only the blanks of a short form that is a dictionary word" do
      short = create(
        :lexeme,
        kind: :word,
        text: "北車",
        readings: {"pinyin" => "běichē"},
        meanings: {"en" => "dictionary gloss"},
        sources: ["TOCFL B1"]
      )

      everyday(
        station("text" => "臺北車站", "en" => "Taipei Main Station", "ru" => "Тайбэй", "abbr" => "北車")
      )

      short.reload
      expect(short.meanings).to(eq("en" => "dictionary gloss", "ru" => "Тайбэй"))
      expect(short.readings).to(eq("pinyin" => "běichē"))
      expect(short.data["variant_of"]).to(eq("臺北車站"))
    end
  end

  describe "the medicine page" do
    let(:medicine) { Rails.root.join("tmp/homonym_medicine_spec_#{SecureRandom.hex(4)}.json") }

    after { medicine.delete if medicine.exist? }

    def import(entries)
      medicine.write(entries.to_json)
      Huayu::MedicineImporter.new(path: medicine).call
    end

    it "keeps a homonym's gloss and examples on the page side" do
      word = dictionary_word("開刀")

      import(
        [
          {
            "text" => "開刀",
            "pinyin" => "kāidāo",
            "en" => "to operate on someone",
            "category" => "treatment",
            "register" => "casual",
            "homonym" => true,
            "examples" => [{"zh" => "他明天要開刀。", "en" => "He has surgery tomorrow."}]
          }
        ]
      )

      word.reload
      expect(word.meanings["en"]).to(eq("happiness"))
      expect(word.data["med"]).to(include("category" => "treatment"))
      expect(word.data.keys).not_to(include("examples", "register"))
      expect(word.page_value("examples").first["zh"]).to(eq("他明天要開刀。"))
      expect(word.page_register).to(eq("casual"))
    end

    it "completes the everyday page's side instead of writing its own when the everyday page owns the word" do
      dictionary_word
      everyday(station("homonym" => true))

      import([station("en" => "medicine gloss", "category" => "hospital", "homonym" => false)])

      word = Lexeme.find_by!(text: "幸福")
      expect(word.meanings["en"]).to(eq("happiness"))
      expect(word.page_meaning(:en)).to(eq("Xingfu (MRT station)"))
      expect(word.data["med"]).to(include("category" => "hospital"))
    end
  end

  describe "the places list" do
    let(:places) { Rails.root.join("tmp/homonym_places_spec_#{SecureRandom.hex(4)}.json") }

    after do
      places.delete if places.exist?
      Huayu::TextAnalyzer.reset_vocabulary!
    end

    it "keeps a place that is a homonym on the page side" do
      word = dictionary_word("中正")
      places.write(
        [{"text" => "中正", "pinyin" => "Zhōngzhèng", "en" => "a district", "belongs" => ["臺北市"]}].to_json
      )

      Huayu::PlaceImporter.new(path: places).call

      word.reload
      expect(word.meanings["en"]).to(eq("happiness"))
      expect(word.data["place"]).to(eq(["臺北市"]))
      expect(word.page_meaning(:en)).to(eq("a district"))
      expect(word.data["pos"]).to(be_nil)
    end
  end

  describe "song vocabulary" do
    let(:songs) { Rails.root.join("tmp/homonym_songs_spec_#{SecureRandom.hex(4)}.json") }

    after do
      songs.delete if songs.exist?
      Huayu::TextAnalyzer.reset_vocabulary!
    end

    it "never overwrites the headline or reading of a dictionary word" do
      word = dictionary_word
      songs.write(
        [
          {
            "text" => "幸福",
            "pinyin" => "xìng fu",
            "zhuyin" => "ㄒㄧㄥˋ ˙ㄈㄨ",
            "en" => "bliss",
            "ru" => "блаженство"
          }
        ].to_json
      )

      Huayu::SongVocabularyImporter.new(path: songs).call

      word.reload
      expect(word.meanings).to(eq("en" => "happiness", "ru" => "счастье"))
      expect(word.readings["pinyin"]).to(eq("xìngfú"))
    end
  end

  describe "dictionary importers on a page-owned headline" do
    it "only fill the blanks" do
      everyday(station("text" => "捷運", "en" => "metro, MRT", "homonym" => false))

      Lexemes::Upserter
        .new
        .word("捷運", meanings: {"en" => "mass rapid transit", "vi" => "tàu điện"}, source: "Textbook B1L08")

      expect(Lexeme.find_by!(text: "捷運").meanings).to(include("en" => "metro, MRT", "vi" => "tàu điện"))
    end
  end
end
