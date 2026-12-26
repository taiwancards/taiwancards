# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Graded reader" do
  it "lists every text under its level" do
    get("/en/graded")

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("Graded reader"))
    Graded::Library.levels.each { |level| expect(response.body).to(include("/graded/#{level}")) }
  end

  it "opens a text and shows its level and its share of new words" do
    level = Graded::Library.levels.first
    text = Graded::Library.texts(level).first

    get("/en/graded/#{level}/#{text.id}")

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include(text.lines.first.name(:en)))
    expect(response.body).to(include(Graded::Levels.find(level).name, "New words: #{text.new_percent}%"))
  end

  it "opens a named text and lists its glosses" do
    read_in("ru")
    level = Graded::Library.levels.first
    text = Graded::Library.texts(level).last

    get("/ru/graded/#{level}/#{text.id}")

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include(text.notes.first.name(:ru)))
  end

  it "sends an unknown tier back to the index" do
    get("/en/graded/nope")

    expect(response).to(redirect_to("/en/graded"))
  end

  it "links every tagged line to its grammar lessons behind a toggle" do
    text = Graded::Library.all.find { |entry| entry.lines.any? { |line| line.grammar.any? } }
    lesson = text.lines.flat_map(&:grammar_lessons).first

    get("/en/graded/#{text.level}/#{text.id}")

    expect(response.body).to(include("data-layer=\"grammar\""))
    expect(response.body).to(include("/en/grammar/#{lesson.slug}"))
    expect(response.parsed_body.css(".layer-grammar")).not_to(be_empty)
  end

  describe "the Taiwan series" do
    let(:series) { Graded::Library.texts("taiwan") }
    let(:page) { response.parsed_body }

    it "has a page of its own, in series order, every text with its share of new words" do
      get("/en/graded/taiwan")

      rows = page.css("ol a")
      expect(rows.pluck("href")).to(eq(series.map { |text| "/en/graded/taiwan/#{text.id}" }))
      expect(rows.zip(series)).to(
        all(satisfy { |row, text|
          row.text.include?(I18n.t("graded.new_share", percent: text.new_percent, locale: :en))
        })
      )
      expect(page.at_css("a[aria-current='page'][href='/en/graded/taiwan']").text).to(include(series.size.to_s))
    end

    it "is one press away from the levels, the menu and the culture notes" do
      get("/en/graded")

      expect(page.at_css("main a[href='/en/graded/taiwan']").text).to(include("Stories about Taiwan"))
      expect(page.css("a[href='/en/graded/taiwan']").size).to(be > 1)

      get("/en/culture")

      expect(page.at_css("main a[href='/en/graded/taiwan']")).to(be_present)
    end

    it "names the group in every language", :no_auth do
      {
        en: "Stories about Taiwan",
        ru: "Рассказы о Тайване",
        de: "Geschichten über Taiwan",
        vi: "Truyện về Đài Loan",
        id: "Cerita tentang Taiwan",
        ja: "台湾のお話"
      }.each do |locale, name|
        get("/#{locale}/graded/taiwan")

        shown = response.parsed_body
        expect(shown.at_css("h1").text).to(eq(name))
        expect(shown.at_css("ol a").text).to(include(series.first.title(locale)))
        expect(response.headers["Cache-Control"]).to(include("public"))

        get("/#{locale}/graded/taiwan/#{series.first.id}")

        expect(response).to(have_http_status(:ok))
        expect(response.body).to(include(ERB::Util.html_escape(series.first.lines.second.name(locale))))
      end
    end

    it "lists only the series beside an open text and leads to the next one", :no_auth do
      get("/en/graded/taiwan/#{series.first.id}")

      shelf = page.css("details ol a[href*='/graded/']").pluck("href")
      expect(shelf).to(eq(series.map { |text| "/en/graded/taiwan/#{text.id}" }))
      expect(page.css("a").find { |link| link.text.strip == "Next text" }["href"])
        .to(eq("/en/graded/taiwan/#{series.second.id}"))
      expect(response.headers["Cache-Control"]).to(include("public"))
    end

    it "ends with the last text of the group" do
      get("/en/graded/taiwan/#{series.last.id}")

      expect(response.body).to(include("last text in this group"))

      post("/en/graded/taiwan/#{series.last.id}/done")

      expect(response).to(redirect_to("/en/graded/taiwan"))
    end

    it "records a finished text, moves on and counts it in the group" do
      post("/en/graded/taiwan/#{series.first.id}/done", params: {score: 1})

      expect(response).to(redirect_to("/en/graded/taiwan/#{series.second.id}"))
      expect(GradedCompletion.find_by(user: current_user, text_id: series.first.id)).to(be_quizzed)

      get("/en/graded/taiwan")

      expect(page.at_css("main").text).to(include("1 of #{series.size} read"))
      expect(page.css("ol a svg").size).to(eq(1))
    end

    it "leads from an old or a wrong level to the place of the text" do
      text = series.first

      get("/en/graded/#{text.level}/#{text.id}")

      expect(response).to(redirect_to("/en/graded/taiwan/#{text.id}"))
    end
  end

  describe "the stories in zhuyin" do
    let(:text) { Graded::Library.texts("zhuyin").first }
    let(:page) { response.parsed_body }

    before do
      line = text.lines.first.zh
      syllables = line.scan(/\p{Han}/).map { "ㄅㄚ" }.join(" ")
      allow_any_instance_of(Graded::Readings).to(
        receive(:lines).and_return({line => Struct.new(:zhuyin, :pinyin).new(syllables, "")})
      )
    end

    it "shows a line in zhuyin and keeps its characters behind a press" do
      get("/en/graded/zhuyin/#{text.id}")

      first = page.at_css(".reading-line")
      expect(first.at_css("[data-analyzer-target='word']").text).to(include("ㄅㄚ"))
      expect(first.at_css("details").text).to(include("Show the characters", text.lines.first.zh))
    end
  end

  describe "reading tools" do
    let(:level) { Graded::Library.levels.first }
    let(:text) { Graded::Library.texts(level).first }
    let(:char) { text.lines.first.zh[/\p{Han}/] }
    let!(:lexeme) { create(:lexeme, kind: :character, text: char, meanings: {"en" => "a meaning"}) }

    before { Huayu::TextAnalyzer.reset_vocabulary! }

    after { Huayu::TextAnalyzer.reset_vocabulary! }

    def page = response.parsed_body

    it "puts the sentences ahead of the new words and the tasks" do
      get("/en/graded/#{level}/#{text.id}")

      expect(response.body.index("reading-line")).to(be < response.body.index("<h2"))
    end

    it "offers a translation for one sentence and the sentence-by-sentence mode" do
      get("/en/graded/#{level}/#{text.id}")

      expect(page.css(".reading-line").size).to(eq(text.lines.size))
      expect(page.css(".reading-line [data-action='reading#toggleLine']").size).to(eq(text.lines.size))
      expect(page.css("[data-layer='focus']").size).to(eq(1))
      expect(page.css(".focus-bar [data-action='reading#next']").size).to(eq(1))
    end

    it "counts the words of the text already in study and marks them" do
      Lexemes::Activator.new(user: current_user).call(lexeme)

      get("/en/graded/#{level}/#{text.id}")

      expect(page.css("[data-reading-target='saved']").text).to(eq("1"))
      expect(page.css(".word-saved[data-lexeme-id='#{lexeme.id}']")).not_to(be_empty)
    end

    it "gives the share of the words already known, not the words only started" do
      other = text.lines.map(&:zh).join.scan(/\p{Han}/).uniq.second
      create(:lexeme, kind: :character, text: other, meanings: {"en" => "another meaning"})
      Huayu::TextAnalyzer.reset_vocabulary!
      Lexemes::Activator.new(user: current_user).call(lexeme)

      get("/en/graded/#{level}/#{text.id}")
      expect(page.css("[data-known-share]").text.strip).to(eq("Learned: 0%"))

      LexemeMemory.owned_by(current_user).where(lexeme:).update_all(state: LexemeMemory.states[:review])

      get("/en/graded/#{level}/#{text.id}")
      expect(page.css("[data-known-share]").text.strip).to(eq("Learned: 50%"))
    end

    it "adds every new word of the text and leaves it in study only once" do
      2.times { post("/en/graded/#{level}/#{text.id}/words") }

      expect(response).to(redirect_to("/en/graded/#{level}/#{text.id}"))
      expect(LexemeMemory.owned_by(current_user).where(lexeme:).active).not_to(be_empty)
      expect(LexemeMemory.owned_by(current_user).where(lexeme:).group(:facet).count.values).to(all(eq(1)))
    end

    context("for a visitor with no account", :no_auth) do
      it "asks for a sign-in instead of pretending to save a word" do
        get("/en/graded/#{level}/#{text.id}")

        analyzer = page.at_css("[data-controller~='analyzer']")
        expect(analyzer["data-analyzer-activate-url-value"]).to(be_blank)
        expect(analyzer["data-analyzer-login-url-value"]).to(eq("/en/login"))
        expect(page.css("[data-reading-target='saved']")).to(be_empty)
        expect(page.css("[data-known-share]")).to(be_empty)
        expect(page.css("form[action$='/words']")).to(be_empty)
        expect(response.headers["Cache-Control"]).to(include("public"))
      end

      it "keeps adding words behind the login" do
        post("/en/graded/#{level}/#{text.id}/words")

        expect(response).to(redirect_to(login_path))
      end
    end
  end

  describe "reading progress" do
    let(:level) { Graded::Library.levels.first }
    let(:text) { Graded::Library.texts(level).first }
    let(:following) { Graded::Library.following(text) }

    it "marks a text as read once and moves on to the next one" do
      2.times { post("/en/graded/#{level}/#{text.id}/done") }

      expect(response).to(redirect_to("/en/graded/#{following.group}/#{following.id}"))
      expect(GradedCompletion.where(user: current_user, text_id: text.id).count).to(eq(1))
    end

    it "keeps the best quiz score, counted against the quiz the server builds" do
      post("/en/graded/#{level}/#{text.id}/done", params: {score: 99})
      post("/en/graded/#{level}/#{text.id}/done", params: {score: 1})

      completion = GradedCompletion.find_by(user: current_user, text_id: text.id)
      expect(completion.total).to(be_between(3, 5))
      expect(completion.score).to(eq(completion.total))
    end

    it "offers the quiz with its score wired to the finish form" do
      get("/en/graded/#{level}/#{text.id}")

      page = response.parsed_body
      expect(page.css("[data-controller='course-task']").size).to(be >= 3)
      expect(page.at_css("input[name='score']")["form"]).to(eq(page.at_css("form[action$='/done']")["id"]))
    end

    it "shows the read mark and what comes next" do
      GradedCompletion.record(user: current_user, text_id: text.id)

      get("/en/graded/#{level}/#{text.id}")

      expect(response.parsed_body.css("span").map { |span| span.text.strip }).to(include("Read"))
      expect(response.body).to(include("Up next"))
      expect(response.body).to(include(following.zh))
    end

    it "offers the first unread text of the suggested tier on the index" do
      GradedCompletion.record(user: current_user, text_id: text.id)

      get("/en/graded")

      expect(response.body).to(include("Continue reading"))
      expect(response.body).to(include("/en/graded/#{following.group}/#{following.id}"))
      expect(response.body).to(include("Your level"))
    end

    it "lets a guest read on without a form", :no_auth do
      get("/en/graded/#{level}/#{text.id}")

      expect(response.body).not_to(include("/done"))
      expect(response.body).to(include("to keep track of what you have read"))
      expect(response.headers["Cache-Control"]).to(include("public"))
    end

    it "keeps a guest from recording progress", :no_auth do
      post("/en/graded/#{level}/#{text.id}/done")

      expect(GradedCompletion.count).to(eq(0))
    end
  end
end
