# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Scanned texts in the admin", :no_auth do
  let(:admin) { create(:user, :admin) }
  let(:ann) { create(:user, email: "ann@example.com") }
  let(:bob) { create(:user, email: "bob@example.com") }

  def scan(user, text, **attributes)
    Scan.create!(user:, day: Date.current, bytes: 1, width: 1, height: 1, state: :done, text:, **attributes)
  end

  before do
    scan(ann, "溫泉旅館\n湯屋優惠", edited_text: "溫泉旅館\n湯屋優惠價", legibility: "partly_blurred")
    scan(bob, "藥局營業時間", legibility: "clear")
    scan(bob, "", legibility: "none")
    Scan.create!(user: bob, day: Date.current, bytes: 1, width: 1, height: 1, state: :failed, failure: "timeout")
  end

  it "is for the admin only" do
    sign_in(ann)

    get("/en/admin/scans/texts")
    expect(response).to(redirect_to(%r{/en\z}))
    get("/en/admin/scans/terms")
    expect(response).to(redirect_to(%r{/en\z}))
    get("/en/admin/scans/candidates")
    expect(response).to(redirect_to(%r{/en\z}))
  end

  it "lists every recognized text in its final form, newest first, marking edits and keeping the original" do
    sign_in(admin)

    get("/en/admin/scans/texts")

    expect(response).to(have_http_status(:ok))
    page = Nokogiri::HTML(response.body)
    entries = page.css("article[data-scan-id]")
    expect(entries.size).to(eq(2))
    expect(entries.first.text).to(include("bob@example.com", "clear", "藥局營業時間"))
    expect(entries.first.text).not_to(include("edited"))
    edited = entries.last
    expect(edited.at_css("p[lang='zh-TW']").text).to(eq("溫泉旅館\n湯屋優惠價"))
    expect(edited.text).to(include("ann@example.com", "partly blurred", "edited", "What the model read"))
    expect(edited.at_css("details p").text).to(eq("溫泉旅館\n湯屋優惠"))
  end

  it "filters by learner, by text and to edited texts only" do
    sign_in(admin)

    get("/en/admin/scans/texts", params: {user_id: bob.id})
    expect(response.body).to(include("藥局營業時間"))
    expect(response.body).not_to(include("溫泉旅館"))

    get("/en/admin/scans/texts", params: {q: "優惠價"})
    expect(response.body).to(include("溫泉旅館"))
    expect(response.body).not_to(include("藥局營業時間"))

    get("/en/admin/scans/texts", params: {q: "優惠"})
    expect(Nokogiri::HTML(response.body).css("article[data-scan-id]").size).to(eq(1))

    get("/en/admin/scans/texts", params: {edited: "1"})
    expect(response.body).to(include("溫泉旅館"))
    expect(response.body).not_to(include("藥局營業時間"))
  end

  it "collapses a long text but keeps all of it" do
    sign_in(admin)
    long = "長文" * 300
    scan(ann, long)

    get("/en/admin/scans/texts")

    entry = Nokogiri::HTML(response.body).css("article[data-scan-id]").first
    expect(entry.at_css("details summary")).to(be_present)
    expect(entry.css("p[lang='zh-TW']").map(&:text)).to(include(long))
  end

  it "shows the candidates, words and characters of a window and links them" do
    create(:lexeme, kind: :word, text: "溫泉", meanings: {"en" => "hot spring"})
    Scan.find_each(&:analyze!)
    Scan
      .where(user: ann)
      .update_all(
        terms: {
          "words" => {"溫泉" => 1},
          "characters" => {"溫" => 1},
          "unknown" => {},
          "runs" => {"湯屋" => {"count" => 1, "example" => "湯屋優惠價"}}
        }
      )
    sign_in(admin)

    get("/en/admin/scans/terms", params: {days: 7})

    expect(response).to(have_http_status(:ok))
    page = Nokogiri::HTML(response.body)
    expect(page.at_css("a[href='/en/admin/scans/texts?q=%E6%B9%AF%E5%B1%8B']").text).to(eq("湯屋"))
    expect(response.body).to(include("湯屋優惠價", "Dictionary candidates", "Top words", "Top characters"))
    expect(page.at_css("a[href='/en/dict/%E6%BA%AB%E6%B3%89']").text).to(eq("溫泉"))
    expect(page.at_css("a[href='/en/admin/scans/candidates?days=7']")).to(be_present)

    get("/en/admin/scans/terms", params: {days: "all"})
    expect(page.at_css("a[href='/en/admin/scans/candidates?days=all']")).to(be_nil)
    expect(Nokogiri::HTML(response.body).at_css("a[href='/en/admin/scans/candidates?days=all']")).to(be_present)
  end

  it "never lists a candidate the dictionary has since learned" do
    runs = {"湯屋" => {"count" => 1, "example" => "湯屋"}, "請洽" => {"count" => 1, "example" => "請洽櫃檯"}}
    Scan.where(user: ann).update_all(terms: {"words" => {}, "characters" => {}, "unknown" => {}, "runs" => runs})
    create(:lexeme, kind: :word, text: "請洽", meanings: {"en" => "please contact"})
    sign_in(admin)

    get("/en/admin/scans/candidates", params: {days: "all"})

    expect(response.body).to(eq("text\tkind\tscans\tlearners\texample\n湯屋\trun\t1\t1\t湯屋\n"))
  end

  it "re-reads all texts in the background from a button and says when it last finished" do
    sign_in(admin)

    get("/en/admin/scans/terms")
    expect(response.body).to(include("Re-read all texts", I18n.t("scan.admin.terms.reread.never", locale: :en)))

    expect { post("/en/admin/scans/reread", params: {days: 7}) }.to(have_enqueued_job(ScanRereadJob).exactly(:once))
    expect(response).to(redirect_to("/en/admin/scans/terms?days=7"))
    follow_redirect!
    expect(response.body).to(include(I18n.t("scan.admin.terms.reread.started", locale: :en)))
    expect(Nokogiri::HTML(response.body).at_css("form[action='/en/admin/scans/reread?days=7'] button")["disabled"])
      .to(be_present)

    expect { post("/en/admin/scans/reread") }.not_to(have_enqueued_job(ScanRereadJob))
    Scans::Reread.run
    get("/en/admin/scans/terms")
    expect(response.body).to(include("All texts re-read"))
  end

  it "downloads the candidates as TSV" do
    Scan
      .where(user: ann)
      .update_all(
        terms: {
          "words" => {},
          "characters" => {},
          "unknown" => {},
          "runs" => {"湯屋" => {"count" => 1, "example" => "湯屋優惠價"}}
        }
      )
    sign_in(admin)

    get("/en/admin/scans/candidates", params: {days: 30})

    expect(response.media_type).to(eq("text/tab-separated-values"))
    expect(response.headers["Content-Disposition"]).to(include("attachment", "scan-candidates-30-"))
    expect(response.body).to(eq("text\tkind\tscans\tlearners\texample\n湯屋\trun\t1\t1\t湯屋優惠價\n"))
  end

  it "is linked from the scans page" do
    sign_in(admin)

    get("/en/admin/scans")

    expect(response.body).to(include("/en/admin/scans/texts", "/en/admin/scans/terms"))
    expect(response.body).not_to(include("recognized text kept"))
  end
end
