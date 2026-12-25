# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Sections that arrive when they are opened" do
  def collected(kind, rows)
    Collection.create!(kind:, name: kind.to_s).tap do |collection|
      collection.add_lexemes(rows.map { |text, data| create(:lexeme, text:, data:).id })
    end
  end

  def page = Nokogiri::HTML5(response.body)

  def frames(document = page) = document.css("main turbo-frame[loading=lazy]")

  before do
    use_course_fixture(CourseTasksFixture::DATA)
    collected(
      :medicine,
      "心臟" => {"med" => {"category" => "organs"}},
      "陪病證" => {"med" => {"category" => "hospital"}}
    )
    collected(
      :games,
      "聽牌" => {"game" => {"name" => "mahjong", "category" => "call"}},
      "屁胡" => {"game" => {"name" => "mahjong", "category" => "pattern"}}
    )
  end

  {
    "/en/medicine" => ["陪病證", "/en/medicine/hospital"],
    "/en/games" => ["屁胡", "/en/games/mahjong/pattern"],
    "/en/metro" => ["橋頭火車站", "/en/metro/kaohsiung"],
    "/en/course" => [nil, "/en/course/stages/novice2"]
  }.each do |path, (text, address)|
    it "leaves a plain link to the section on #{path} and shows it there in full", :no_auth do
      get(path)
      frame = frames.find { |candidate| candidate.at_css("a")["href"].split("#").first == address }

      expect(frame["src"]).to(eq("#{address}/part"))
      expect(frame["target"]).to(eq("_top"))
      expect(page.at_css("main").text).not_to(include(text)) if text

      get(address)
      expect(response).to(have_http_status(:ok))
      expect(page.at_css("link[rel=canonical]")["href"]).to(end_with(address))
      expect(page.css("main turbo-frame[id='#{frame["id"]}']")).to(be_empty)
      expect(page.at_css("main").text).to(include(text)) if text
    end

    it "lets a shared cache hold the section of #{path}, bare, whoever asks for it", :no_auth do
      get("#{address}/part")
      plain = response.body
      get("#{address}/part", headers: {"Turbo-Frame" => "any"})

      expect(response.body).to(eq(plain))
      expect(response.headers["Cache-Control"]).to(include("public", "s-maxage="))
      expect(response.headers["Set-Cookie"]).to(be_blank)
      expect(response.headers["X-Robots-Tag"]).to(eq("noindex"))
      expect(response.body).not_to(include("<main", "<html"))
    end
  end

  it "keeps a learner's section private and gives it their buttons" do
    get("/en/medicine/hospital/part", headers: {"Turbo-Frame" => "med-hospital-words"})

    expect(response.headers["Cache-Control"]).not_to(include("public"))
    expect(page.css("form").pluck("action")).to(include("/en/quick_add"))
  end

  it "does not count an opened section as a visit to a page" do
    expect { get("/en/medicine/hospital/part") }.not_to(change(ActivityEvent, :count))
    expect { get("/en/medicine/hospital") }.to(change(ActivityEvent, :count).by(1))
  end

  it "answers 404 to a section that does not exist", :no_auth do
    %w[
      /en/medicine/nothing
      /en/medicine/nothing/part
      /en/games/mahjong/nothing
      /en/games/chess/call
      /en/games/chess/call/part
      /en/metro/nowhere
      /en/metro/nowhere/part
      /en/course/stages/z9
      /en/course/stages/z9/part
    ]
      .each do |path|
        get(path)

        expect(response).to(have_http_status(:not_found), path)
      end
  end

  it "writes every section into the page while the offline packs are built", :no_auth do
    allow(Offline).to(receive(:rendering?).and_return(true))

    %w[/en/medicine /en/games /en/metro /en/course].each do |path|
      get(path)

      expect(response).to(have_http_status(:ok), path)
      expect(frames).to(be_empty, path)
    end
  end
end
