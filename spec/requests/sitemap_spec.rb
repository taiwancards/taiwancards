# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Sitemap", :no_auth do
  def sitemap_text
    response.media_type == "application/gzip" ? ActiveSupport::Gzip.decompress(response.body) : response.body
  end

  it "lists one child sitemap per section and stays free of a locale prefix" do
    get("/sitemap.xml")

    expect(response).to(have_http_status(:ok))
    expect(response.media_type).to(eq("application/xml"))
    expect(sitemap_text).to(include("<sitemapindex"))
    expect(sitemap_text).to(include("/sitemaps/pages.xml.gz"))
    expect(sitemap_text).not_to(include("/en/sitemap"))
  end

  it "offers every locale of a page as an alternate of the same address" do
    get("/sitemaps/pages.xml.gz")

    expect(response).to(have_http_status(:ok))
    expect(sitemap_text).to(include("<loc>http://www.example.com/en/dict</loc>"))
    expect(sitemap_text).to(include("hreflang=\"ru\" href=\"http://www.example.com/ru/dict\""))
    expect(sitemap_text).to(include("hreflang=\"x-default\" href=\"http://www.example.com/en/dict\""))
  end

  it "lists the comparison with other varieties in every edition" do
    get("/sitemaps/pages.xml.gz")

    expect(sitemap_text).to(include("hreflang=\"vi\" href=\"http://www.example.com/vi/variants\""))
    expect(sitemap_text).to(include("hreflang=\"de\" href=\"http://www.example.com/de/variants\""))
    expect(sitemap_text).to(include("hreflang=\"de\" href=\"http://www.example.com/de/dict\""))
    expect(sitemap_text).to(include("hreflang=\"id\" href=\"http://www.example.com/id/variants\""))
    expect(sitemap_text).to(include("hreflang=\"id\" href=\"http://www.example.com/id/dict\""))
  end

  it "lists the kanji bridge under its Japanese address alone" do
    get("/sitemaps/pages.xml.gz")

    expect(sitemap_text).to(include("<loc>http://www.example.com/ja/kanji</loc>"))
    expect(sitemap_text).not_to(include("http://www.example.com/en/kanji"))
  end

  it "carries an entry for a character that has a reading and skips one that has nothing" do
    create(:lexeme, kind: :character, text: "水", readings: {"zhuyin" => "ㄕㄨㄟˇ"})
    create(:lexeme, kind: :character, text: "㐀")

    get("/sitemaps/characters.xml.gz")

    expect(sitemap_text).to(include("/characters/#{ERB::Util.url_encode("水")}"))
    expect(sitemap_text).not_to(include("/characters/#{ERB::Util.url_encode("㐀")}"))
  end

  it "builds a section once per release and serves it again without reading the lexemes" do
    create(:lexeme, kind: :character, text: "水", readings: {"zhuyin" => "ㄕㄨㄟˇ"})

    with_cache do
      get("/sitemaps/characters.xml.gz")
      first = response.body

      queries = []
      counter = -> (*, payload) { queries << payload[:sql] if payload[:sql].include?("lexemes") }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get("/sitemaps/characters.xml.gz") }

      expect(response).to(have_http_status(:ok))
      expect(response.body).to(eq(first))
      expect(queries).to(be_empty)
    end
  end

  it "reads the entries once however many parts a section has" do
    stub_const("Site::Sitemap::CHUNK", 1)
    create(:lexeme, kind: :character, text: "水", readings: {"zhuyin" => "ㄕㄨㄟˇ"})
    create(:lexeme, kind: :character, text: "火", readings: {"zhuyin" => "ㄏㄨㄛˇ"})

    with_cache do
      scans = 0
      counter = -> (*, payload) {
        scans += 1 if payload[:sql].include?("lexeme_senses") && !payload[:sql].include?("COUNT")
      }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
        2.times { |part| get("/sitemaps/characters-#{part + 1}.xml.gz") }
      end

      expect(response).to(have_http_status(:ok))
      expect(scans).to(eq(2))
    end
  end

  it "lists the course and every one of its lessons" do
    get("/sitemaps/pages.xml.gz")

    expect(sitemap_text).to(include("<loc>http://www.example.com/en/course</loc>"))
    expect(sitemap_text).to(
      include("<loc>http://www.example.com/en/course/#{Huayu::CourseLessons.lessons.last.slug}</loc>")
    )
  end

  it "sends every section already gzipped, so a client that asks for no compression still gets the small file" do
    get("/sitemaps/pages.xml.gz", headers: {"Accept-Encoding" => "identity"})

    expect(response).to(have_http_status(:ok))
    expect(response.media_type).to(eq("application/gzip"))
    expect(response.headers["Content-Encoding"]).to(be_nil)
    expect(response.body.byteslice(0, 2).bytes).to(eq([0x1f, 0x8b]))
    expect(sitemap_text).to(start_with("<?xml"))
    expect(response.headers["Cache-Control"]).to(include("public"))
  end

  it "answers a section nobody publishes with a not found" do
    get("/sitemaps/nonsense.xml.gz")

    expect(response).to(have_http_status(:not_found))
  end

  it "lets the shared cache hold the sitemap without splitting it per reader" do
    get("/sitemap.xml")

    expect(response.headers["Cache-Control"]).to(include("public"))
    expect(response.headers["Vary"]).to(eq("Accept-Encoding"))
    expect(response.headers["Set-Cookie"]).to(be_nil)
  end
end

RSpec.describe "Sitemap and data that may be absent", :no_auth do
  def sitemap_text = ActiveSupport::Gzip.decompress(response.body)

  it "never advertises a page whose data has not been deployed" do
    allow(Huayu::TaiwanNames).to(receive(:available?).and_return(false))

    get("/sitemaps/pages.xml.gz")

    expect(response).to(have_http_status(:ok))
    expect(sitemap_text).not_to(include("/names"))
  end

  it "advertises it once the data is there" do
    allow(Huayu::TaiwanNames).to(receive(:available?).and_return(true))

    get("/sitemaps/pages.xml.gz")

    expect(sitemap_text).to(include("/en/names"))
  end
end
