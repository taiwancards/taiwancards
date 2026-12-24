# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Official TOCFL practice sets" do
  def set_row(slug, kind, type, skill, title, count: 2)
    band = slug.include?("novice") ? "Novice" : slug.split("-").second.upcase
    {
      "slug" => slug,
      "band" => band,
      "set" => 1,
      "kind" => kind,
      "type" => type,
      "title" => title,
      "skill" => skill,
      "count" => count,
      "answers" => (1..count).to_h { |n| [n.to_s, "B"] }
    }
  end

  def bundle_row(count: 2)
    {
      "digest" => "feedfacecafe",
      "minutes" => nil,
      "count" => count,
      "levels" => ["Level 1"],
      "clips" => [],
      "parts" => [{"id" => 1, "title" => "選詞填空", "count" => count, "plays" => nil}],
      "scale" => nil,
      "papers" => {}
    }
  end

  let(:sets) do
    [
      set_row("bank-a-reading-gaps-1", "bank", "gaps", "reading", "選詞填空"),
      set_row("real-a-listening-picture-1", "real", "picture", "listening", "看圖回答 Picture Description"),
      set_row("real-novice-listening-part2-1", "real", "part2", "listening", "第二部分 Part Two")
    ]
  end

  let(:mock) { bundle_row(count: 50).merge("minutes" => 60, "digest" => "abc123def456") }
  let(:manifest) do
    {
      "bundles" => sets.to_h { |row| [row["slug"], bundle_row] }.merge(
        "novice-set1-reading" => mock.merge("count" => 25),
        "a-set1-listening" => mock,
        "b-set1-reading" => mock
      ),
      "speaking" => {"digest" => "0123456789ab", "clips" => ["bank-speaking/N_3_1_1.mp3"]}
    }
  end

  let(:speaking) do
    {
      "audio" => "bank-speaking",
      "tasks" => [
        {
          "id" => "N01000001",
          "band" => "Novice",
          "title" => "第一部分",
          "type" => "part1",
          "text" => "他要買什麼？",
          "image" => "img/N01000001.webp",
          "size" => [859, 744],
          "prepare" => 0,
          "answer" => 10,
          "samples" => [{"score" => 3, "clip" => "N_3_1_1.mp3", "comment" => "發音清楚。"}]
        },
        {
          "id" => "B03000001",
          "band" => "B",
          "title" => "陳述意見",
          "type" => "opinion",
          "text" => "請問你贊成還是不贊成？",
          "image" => "img/B03000001.webp",
          "size" => [1123, 369],
          "prepare" => 60,
          "answer" => 120,
          "samples" => []
        }
      ]
    }
  end

  before do
    allow(Huayu::TocflBundles::MANIFEST).to(receive(:value).and_return(manifest))
    allow(Huayu::TocflPapers::SETS).to(receive(:value).and_return({"sets" => sets}))
    allow(Huayu::TocflSpeaking::DATA).to(receive(:value).and_return(speaking))
    Huayu::TocflBundles.reset!
    Huayu::TocflPapers.reset!
  end

  after do
    RSpec::Mocks.space.reset_all
    Huayu::TocflBundles.reset!
    Huayu::TocflPapers.reset!
  end

  def page = Nokogiri::HTML(response.body)

  context("as a guest", :no_auth) do
    it "keeps the mock tests first in a band and folds the sets by kind and question type" do
      get("/exams")

      band = page.at("#band-a")
      expect(band.css("a[href*='/exams/']").pluck("href")).to(
        eq(%w[/en/exams/a-set1-listening /en/exams/real-a-listening-picture-1 /en/exams/bank-a-reading-gaps-1])
      )
      real, bank = band.css("details[data-exam-sets]")
      expect(real["data-exam-sets"]).to(eq("real"))
      expect(real["open"]).to(be_nil)
      expect(real.text).to(include("Real exam questions", "Picture questions", "看圖回答"))
      expect(bank.text).to(include("Official question bank", "Fill in the gaps", "選詞填空"))
      expect(page.css("nav a[href^='#band-']").pluck("href")).to(eq(%w[#band-novice #band-a #band-b]))
    end

    it "links the ten Band B study guides to the official site and offers the speaking tasks" do
      get("/exams")

      guides = page.at("#band-b [data-exam-guides]")
      expect(guides.css("li").size).to(eq(10))
      expect(guides.css("li a").pluck("href")).to(
        all(start_with("https://tocfl.edu.tw/tocfl/assets/files/studyguide/"))
      )
      expect(page.at("#band-a [data-exam-guides]")).to(be_nil)
      expect(page.css("a").pluck("href")).to(include("/en/exams/speaking"))
    end

    it "opens a set with its author and source, and without exam mode, time or score table" do
      get("/exams/bank-a-reading-gaps-1")

      credit = page.at("[data-exam-credit='bank']")
      expect(credit.text).to(include("國家華語測驗推動工作委員會"))
      expect(credit.text).not_to(match(/©|free/))
      expect(credit.at("a")["href"]).to(eq("https://tocfl.edu.tw/tocfl/index.php/exam/test/page/1"))
      expect(page.at("h1").text).to(eq("Fill in the gaps · Set 1"))
      expect(page.css("input[name=mode]")).to(be_empty)
      expect(response.body).not_to(include("/tocfl_pdf/"))
      player = page.at("[data-controller='exam-player']")
      expect(player["data-exam-player-mock-value"]).to(eq("false"))
      expect(JSON.parse(player["data-exam-player-strings-value"])).to(include("review_missed", "explanation"))
    end

    it "names the author of real exam questions and links to the page they were released on" do
      get("/exams/real-a-listening-picture-1")

      credit = page.at("[data-exam-credit='real']")
      expect(credit.text).to(include("past TOCFL exams", "國家華語測驗推動工作委員會"))
      expect(credit.at("a")["href"]).to(eq("https://tocfl.edu.tw/tocfl/index.php/exam/study_resources/page/7"))
      expect(page.css("input[name=mode]")).to(be_empty)
    end

    it "leaves the mock tests as they were" do
      get("/exams/a-set1-listening")

      expect(page.css("input[name=mode]").pluck("value")).to(eq(%w[practice exam]))
      expect(page.at("[data-exam-credit='mock'] a")["href"]).to(start_with("https://tocfl.edu.tw/"))
      expect(page.at("[data-controller='exam-player']")["data-exam-player-mock-value"]).to(eq("true"))
    end

    it "shows the speaking tasks with the official timing and scored samples, from a shareable page" do
      get("/exams/speaking")

      expect(response).to(have_http_status(:ok))
      expect(response.headers["Cache-Control"]).to(include("public"))
      novice, opinion = page.css("[data-controller='speaking-task']")
      expect(novice["data-speaking-task-prepare-value"]).to(eq("0"))
      expect(novice["data-speaking-task-answer-value"]).to(eq("10"))
      expect(novice.at("img")["src"]).to(end_with("/tocfl_papers/speaking/img/N01000001.webp?v=0123456789ab"))
      expect(novice.at("details audio")["src"]).to(end_with("/tocfl_official/bank-speaking/N_3_1_1.mp3"))
      expect(novice.at("details").text).to(include("Score: 3", "發音清楚。"))
      expect(opinion.text).to(include("60 s to prepare", "120 s to answer", "請問你贊成還是不贊成？"))
      expect(page.at("[data-exam-credit='speaking'] a")["href"]).to(end_with("/exam/test/page/37"))
    end

    it "hides the speaking tasks until their files are published" do
      manifest.delete("speaking")

      get("/exams/speaking")
      expect(response).to(have_http_status(:not_found))

      get("/exams")
      expect(page.css("a").pluck("href")).not_to(include("/en/exams/speaking"))
    end

    it "counts only the mock tests where the features page promises a timer and passing scores" do
      expect(Site::Starts.new.count(:exams)).to(eq(3))
    end
  end

  context("when signed in") do
    let!(:learner) { sign_in(create(:user)) }

    it "keeps the best score of a set beside the scores of the mock tests" do
      CourseCompletion.record(user: learner, slug: "tocfl:a-set1-listening", score: 37, total: 50)
      post("/exams/bank-a-reading-gaps-1/result", params: {answers: {"1" => "B", "2" => "A"}}, as: :json)
      expect(response.parsed_body).to(include("score" => 1, "total" => 2, "best" => 1))

      get("/exams")

      expect(page.at("[data-slug='a-set1-listening']").text.strip).to(eq("best 37/50"))
      expect(page.at("[data-slug='bank-a-reading-gaps-1']").text.strip).to(eq("1/2"))
    end
  end
end
