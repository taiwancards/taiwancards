# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Changelog" do
  FRAME = "<turbo-frame id=\"changelog\" src=\"/changelog/news\" target=\"_top\">"

  def seen!(version) = current_user.update_columns(changelog_seen_version: version, created_at: 1.week.ago)

  def release(version, *traits, items: nil, **attributes)
    texts = Locales::STORED.index_with { |_key| {"items" => items || "Fixture #{version} line"} }
    create(:changelog_release, :published, *traits, version:, texts:, **attributes)
  end

  def framed? = response.body.include?("turbo-frame id=\"changelog\"")

  context("with published releases") do
    before do
      release("1.9", released_on: Date.new(2026, 10, 1))
      release("1.10", :quiet, released_on: Date.new(2026, 11, 1))
      release("2.0", released_on: Date.new(2026, 11, 20), items: "Course line\nSecond course line")
      release("2.1", :quiet, released_on: Date.new(2026, 11, 25))
      create(:changelog_release, version: "3.0")
    end

    describe "the lazy frame" do
      it "loads after the page for a user who has seen nothing" do
        seen!(nil)

        get("/practice")

        expect(response).to(have_http_status(:ok))
        expect(response.body).to(include(FRAME))
      end

      it "stays away once the latest release is seen" do
        seen!("2.1")

        get("/practice")

        expect(framed?).to(be(false))
      end

      it "stays away for releases without the pop-up and marks the history link instead" do
        seen!("2.0")

        get("/practice")

        expect(framed?).to(be(false))
        expect(response.body).to(include(I18n.t("changelog.unseen")))
      end

      it "never interrupts a review, the reader or placement" do
        seen!(nil)

        %w[/study /reader /placement].each do |path|
          get(path)

          expect(response).to(have_http_status(:ok), path)
          expect(framed?).to(be(false), path)
        end
      end

      it "waits while the language dialog is open" do
        seen!(nil)
        current_user.update!(prefs: {})

        get("/practice")

        expect(response.body).to(include("language-dialog"))
        expect(framed?).to(be(false))
      end

      it "costs one small query on a signed-in page" do
        seen!("2.1")
        get("/practice")

        report = count_queries { get("/practice") }

        expect(report.statements.grep(/changelog_releases/).size).to(eq(1))
      end
    end

    describe "after the owner publishes" do
      it "opens the dialog for a user who had seen an older release and for one who has seen nothing" do
        older = create(:user, created_at: 1.week.ago).tap { |member|
          member.update_column(:changelog_seen_version, "2.1")
        }
        nobody = create(:user, created_at: 1.week.ago).tap { |member|
          member.update_column(:changelog_seen_version, nil)
        }

        sign_in(older)
        get("/practice")
        expect(framed?).to(be(false))

        ChangelogRelease
          .find_by!(version: "3.0")
          .update!(texts: Locales::STORED.index_with { |key| {"items" => "Fresh #{key}"} })
        ChangelogRelease.find_by!(version: "3.0").publish

        [older, nobody].each do |member|
          sign_in(member)
          get("/practice")
          expect(response.body).to(include(FRAME), member.email)

          get("/changelog/news")
          expect(response.body).to(include("Fresh en"), member.email)
        end
      end
    end

    describe "GET /changelog/news" do
      it "renders one dialog with the whole published history, newest first, nothing folded" do
        seen!(nil)

        get("/changelog/news", headers: {"Turbo-Frame" => "changelog"})

        expect(response).to(have_http_status(:ok))
        body = response.body
        expect(body.scan("<dialog").size).to(eq(1))
        expect(body).not_to(include("<html", "<details"))
        expect(body.scan(/Version ([\d.]+)/).flatten).to(eq(%w[2.1 2.0 1.10 1.9]))
        expect(body).to(include("Fixture 1.9 line"))
        expect(body).not_to(include("Fixture 3.0 line"))
        expect(body).to(include("November 25, 2026", "datetime=\"2026-11-25\""))
        expect(body).to(include("<li class=\"break-words\">Second course line</li>"))
        expect(body).to(match(%r{<p class="[^"]*text-\[0\.9375rem\] text-foreground break-words">Fixture 2.1 line</p>}))
        expect(body).to(match(%r{<p class="[^"]*text-sm text-muted-foreground break-words">Fixture 1.9 line</p>}))
        expect(body).to(include("data-changelog-version-value=\"2.1\""))
        expect(body).to(include("data-changelog-url-value=\"/changelog/seen\""))
        expect(body).to(include("href=\"/en/changelog\""))
      end

      it "speaks the user's language, with the date in its own format" do
        seen!("1.10")
        read_in("ru")

        get("/changelog/news")

        expect(response.body).to(include("Версия 2.0", "20 ноября 2026"))
        expect(response.body).to(include("Версия 1.9", "Версия 1.10"))
        expect(response.body).to(include("href=\"/ru/changelog\""))
        expect(response.body).not_to(include("<details"))
      end

      it "lets a heading replace the version line, and escapes the text" do
        ChangelogRelease.find_by!(version: "2.1").update!(
          texts: Locales::STORED.index_with { |_key|
            {"heading" => "Dozens of small versions", "items" => "<b>bold</b>"}
          }
        )
        seen!("2.0")
        release("2.2")

        get("/changelog/news")

        expect(response.body).to(include("Dozens of small versions", "&lt;b&gt;bold&lt;/b&gt;"))
        expect(response.body).not_to(include("Version 2.1", "<b>bold</b>"))
        expect(response.body).to(include("Version 2.2"))
      end

      it "links a site page from an item in the reader's language, in a new tab, and leaves the dialog open" do
        seen!("2.1")
        read_in("ja")
        release("2.2", items: "[コース](/course)：全137課\n[外](https://example.com) と [文法](/grammar)")

        get("/changelog/news")

        body = response.body
        course = body[%r{<a [^>]*href="/ja/course"[^>]*>コース</a>}]
        expect(course).to(include("target=\"_blank\"", "rel=\"noopener\"", "text-primary underline"))
        expect(course).not_to(include("changelog#dismiss"))
        expect(body).to(include("</a>：全137課", "[外](https://example.com) と <a"))
        expect(body).to(include('href="/ja/grammar">文法</a>'))
        expect(body).not_to(include("[コース]", "href=\"https://example.com\""))
      end

      it "answers an empty frame when there is nothing to announce" do
        seen!("2.0")

        get("/changelog/news")

        expect(response).to(have_http_status(:ok))
        expect(response.body).to(include("<turbo-frame id=\"changelog\">"))
        expect(response.body).not_to(include("<dialog"))
      end

      it "is not recorded as a page visit" do
        seen!(nil)

        expect { get("/changelog/news") }.not_to(change(ActivityEvent, :count))
      end
    end

    describe "PATCH /changelog/seen" do
      it "marks everything published as seen, and repeating it changes nothing" do
        seen!(nil)

        patch("/changelog/seen")
        expect(response).to(have_http_status(:no_content))
        expect(current_user.reload.changelog_seen_version).to(eq("2.1"))

        patch("/changelog/seen")
        expect(current_user.reload.changelog_seen_version).to(eq("2.1"))

        get("/practice")
        expect(framed?).to(be(false))
      end

      it "stops at the version the dialog showed, so a release published while it was open still pops up" do
        seen!(nil)

        patch("/changelog/seen", params: {version: "2.0"})
        expect(current_user.reload.changelog_seen_version).to(eq("2.0"))

        patch("/changelog/seen", params: {version: "1.9"})
        expect(current_user.reload.changelog_seen_version).to(eq("2.0"))

        patch("/changelog/seen", params: {version: "3.0"})
        expect(current_user.reload.changelog_seen_version).to(eq("2.1"))
      end

      it "is refused while an admin looks through a member's eyes" do
        member = create(:user)
        member.update_column(:changelog_seen_version, nil)
        sign_in(create(:user, :admin))
        post(admin_impersonate_path(member))

        patch("/changelog/seen", headers: {"Accept" => "application/json"})

        expect(response).to(have_http_status(:forbidden))
        expect(member.reload.changelog_seen_version).to(be_nil)
      end
    end

    describe "GET /changelog" do
      it "marks everything seen for a signed-in reader" do
        seen!(nil)

        get("/changelog")

        expect(response).to(have_http_status(:ok))
        expect(current_user.reload.changelog_seen_version).to(eq("2.1"))
        expect(framed?).to(be(false))
        expect(response.body).not_to(include(I18n.t("changelog.unseen")))
      end
    end

    context("for a guest", :no_auth) do
      it "shows the published history, newest first, from the edge cache" do
        get("/changelog")

        expect(response).to(have_http_status(:ok))
        expect(response.headers["Cache-Control"]).to(include("public", "s-maxage="))
        expect(response.headers["Set-Cookie"]).to(be_blank)
        expect(response.body.scan(/Fixture ([\d.]+) line/).flatten).to(eq(%w[2.1 1.10 1.9]))
        expect(response.body).to(include("Version 2.0", "Course line"))
        expect(response.body).not_to(include("Fixture 3.0 line", "<dialog", "changelog#dismiss"))
      end

      it "links the history from the header and the footer without a dot or a frame" do
        get("/grammar")

        expect(response.body.scan("href=\"/en/changelog\"").size).to(eq(2))
        expect(response.body).not_to(include("turbo-frame id=\"changelog\"", I18n.t("changelog.unseen")))
      end

      it "keeps the history one press away on every screen, as the last button of the header" do
        get("/grammar")

        last = response.parsed_body.css("header > div:not([aria-hidden]) a").last
        expect(last["href"]).to(eq("/en/changelog"))
        expect(last["class"].split).to(include("inline-flex"))
        expect(last["class"].split).not_to(include("hidden"))
      end

      it "does not let guests mark anything or fetch the dialog" do
        patch("/changelog/seen")
        expect(response).to(redirect_to(login_path))

        get("/changelog/news")
        expect(response).to(redirect_to(login_path))
      end

      it "links a site page from an item in a new tab, in the page's language" do
        release("2.2", items: "[Учебник](/course) — 137 уроков\n<b>bold</b> [x](//example.com)")

        get("/ru/changelog")

        body = response.body
        expect(body).to(
          match(
            %r{<a class="[^"]*text-primary underline[^"]*" target="_blank" rel="noopener" href="/ru/course">Учебник</a>\u00A0— 137 уроков}
          )
        )
        expect(body).to(include("&lt;b&gt;bold&lt;/b&gt; [x](//example.com)"))
        expect(body).not_to(include("changelog#dismiss", "href=\"//example.com\"", "<b>bold</b>"))
      end

      it "lists the history in the sitemap" do
        get("/sitemaps/pages.xml.gz")

        expect(ActiveSupport::Gzip.decompress(response.body)).to(include("/en/changelog"))
      end

      it "greets a newcomer with the dialog once, after the language, the goal and the first card" do
        OmniAuth.config.test_mode = true
        OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(
          provider: "google_oauth2",
          uid: "changelog-newcomer",
          info: {email: "newcomer@example.com", name: "Newcomer"},
          credentials: {token: "t", refresh_token: "r", expires_at: 2.hours.from_now.to_i}
        )

        get("/auth/google_oauth2/callback")

        newcomer = User.find_by!(google_uid: "changelog-newcomer")
        expect(newcomer.changelog_seen_version).to(be_nil)

        get("/practice")
        expect(response.body).to(include("language-dialog"))
        expect(framed?).to(be(false))

        post("/locale/en")
        get("/practice")
        expect(framed?).to(be(false))

        post("/start", params: {goal: User::GOALS.first, level: "zero"})
        get("/practice")
        expect(framed?).to(be(false))

        LexemeMemory.create!(
          user: newcomer,
          lexeme: create(:lexeme),
          facet: :recognition,
          state: :learning,
          activated_at: Time.current
        )
        get("/practice")
        expect(response.body).to(include(FRAME))

        patch("/changelog/seen", params: {version: "2.1"})
        get("/practice")
        expect(framed?).to(be(false))
        expect(newcomer.reload.changelog_seen_version).to(eq("2.1"))
      end

      it "reaches a newcomer who skipped the goal a day later" do
        newcomer = create(:user, :undecided)
        sign_in(newcomer)

        get("/practice")
        expect(framed?).to(be(false))

        travel(25.hours) { get("/practice") }
        expect(response.body).to(include(FRAME))
      end
    end
  end

  context("with nothing published") do
    before { create(:changelog_release, version: "1.0") }

    it "changes nothing for a signed-in user but still links the history" do
      current_user.update_column(:changelog_seen_version, nil)

      get("/practice")

      expect(framed?).to(be(false))
      expect(response.body).to(include("href=\"/en/changelog\""))
    end

    it "shows a friendly empty history page", :no_auth do
      get("/changelog")

      expect(response).to(have_http_status(:ok))
      expect(response.body).to(include(I18n.t("changelog.page.empty")))
      expect(response.headers["Cache-Control"]).to(include("public"))
    end

    it "keeps the history out of the sitemap", :no_auth do
      get("/sitemaps/pages.xml.gz")

      expect(ActiveSupport::Gzip.decompress(response.body)).not_to(include("/changelog"))
    end
  end
end
