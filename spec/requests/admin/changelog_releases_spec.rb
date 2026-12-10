# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin changelog releases" do
  let!(:admin) { sign_in(create(:user, :admin)) }
  let(:cloudflare) { instance_double(Render::Cloudflare, purge: true) }

  def texts(**overrides)
    Locales::STORED.to_h { |key| [key, {"heading" => "", "items" => overrides.fetch(key.to_sym, "Line in #{key}")}] }
  end

  def form(version: "5.0", step: nil, **fields)
    {changelog_release: {version:, released_on: "2026-12-01", announce: "1", texts: texts, **fields}, step:}.compact
  end

  before { allow(Render::Cloudflare).to(receive(:new).and_return(cloudflare)) }

  describe "authorization" do
    let(:release) { create(:changelog_release) }

    it "refuses a member on every screen and action" do
      sign_in(create(:user))

      [
        -> { get(admin_changelog_releases_path) },
        -> { get(new_admin_changelog_release_path) },
        -> { get(edit_admin_changelog_release_path(release)) },
        -> { get(preview_admin_changelog_release_path(release)) },
        -> { post(admin_changelog_releases_path, params: form) },
        -> { patch(admin_changelog_release_path(release), params: form(step: "publish")) },
        -> { delete(admin_changelog_release_path(release)) }
      ].each do |action|
        action.call
        expect(response).to(redirect_to(root_path))
      end

      expect(release.reload).to(be_draft)
      expect(ChangelogRelease.count).to(eq(1))
    end

    it "sends a guest to sign in", :no_auth do
      reset!

      get(admin_changelog_releases_path)

      expect(response).to(redirect_to(login_path))
    end
  end

  it "lists releases newest version first with state, pop-up and languages" do
    create(:changelog_release, :published, version: "1.9")
    create(:changelog_release, version: "1.10", announce: false, texts: {"en" => {"items" => "Only English"}})

    get(admin_changelog_releases_path)

    expect(response).to(have_http_status(:ok))
    body = response.body
    expect(body.index(">1.10<")).to(be < body.index(">1.9<"))
    expect(body).to(include("Draft", "Published", "History only", "Pop-up", "New release"))
    expect(body.scan("border-dashed border-destructive").size).to(eq(5))
  end

  it "shows a linked first item as plain text in the list" do
    create(:changelog_release, version: "2.0", texts: {"en" => {"items" => "[Course](/course): new lessons"}})

    get(admin_changelog_releases_path)

    expect(response.body).to(include(">Course: new lessons<"))
    expect(response.body).not_to(include("[Course]"))
  end

  it "shows every language on one form with live counts and the empty ones named" do
    get(new_admin_changelog_release_path)

    expect(response).to(have_http_status(:ok))
    Locales::STORED.each do |key|
      expect(response.body).to(
        include(
          "name=\"changelog_release[texts][#{key}][items]\"",
          "name=\"changelog_release[texts][#{key}][heading]\""
        )
      )
    end

    expect(response.body).to(include("Still empty: English, Русский", "data-controller=\"changelog-editor\""))
    expect(response.body.scan(ERB::Util.html_escape(I18n.t("changelog.admin.items_hint"))).size).to(eq(6))
    expect(response.body).to(
      include(
        "aria-describedby=\"changelog_release_texts_ind_items_hint\"",
        "id=\"changelog_release_texts_ind_items_hint\""
      )
    )
    expect(response.body).to(match(/<button[^>]*value="publish"[^>]*disabled/))
  end

  it "saves a draft with empty languages, then publishes it and purges the guest history" do
    post(admin_changelog_releases_path, params: form(texts: texts(ja: "")))

    release = ChangelogRelease.last
    expect(response).to(redirect_to(edit_admin_changelog_release_path(release)))
    expect(release).to(be_draft)
    expect(cloudflare).not_to(have_received(:purge))

    patch(admin_changelog_release_path(release), params: form(step: "publish", texts: texts(ja: "")))
    expect(response).to(have_http_status(:unprocessable_content))
    expect(response.body).to(include("Still empty: 日本語"))
    expect(release.reload).to(be_draft)

    patch(admin_changelog_release_path(release), params: form(step: "publish"))
    expect(response).to(redirect_to(edit_admin_changelog_release_path(release)))
    expect(release.reload).to(be_published)
    expect(release.items("ja")).to(eq(["Line in ja"]))
    urls = Locales::ALL.map { |code| "http://www.example.com/#{code}/changelog" }
    expect(cloudflare).to(have_received(:purge).with(urls).once)
  end

  it "edits a published release without unlocking the version and purges again" do
    release = create(:changelog_release, :published, version: "4.0")

    patch(admin_changelog_release_path(release), params: form(version: "4.1", texts: texts(en: "Reworded")))
    expect(response).to(have_http_status(:unprocessable_content))
    expect(release.reload.version).to(eq("4.0"))
    expect(cloudflare).not_to(have_received(:purge))

    get(edit_admin_changelog_release_path(release))
    expect(response.body).to(
      match(
        /<input[^>]*disabled[^>]*name="changelog_release\[version\]"|<input[^>]*name="changelog_release\[version\]"[^>]*disabled/
      )
    )

    patch(admin_changelog_release_path(release), params: {changelog_release: {texts: texts(en: "Reworded")}})
    expect(release.reload.items("en")).to(eq(["Reworded"]))
    expect(release).to(be_published)
    expect(cloudflare).to(have_received(:purge).once)
  end

  it "warns when the configured edge refuses the purge" do
    allow(cloudflare).to(receive(:purge).and_return(false))
    allow(Render::Cloudflare).to(receive(:configured?).and_return(true))
    release = create(:changelog_release, :published)

    patch(admin_changelog_release_path(release), params: form(version: release.version, texts: texts(en: "Changed")))

    expect(flash[:alert]).to(eq(I18n.t("changelog.admin.edge_stale")))
  end

  it "warns when a published version sits below one users may already have seen" do
    create(:changelog_release, :published, version: "5.0")
    release = create(:changelog_release, version: "4.5")

    patch(admin_changelog_release_path(release), params: form(version: "4.5", step: "publish"))

    expect(release.reload).to(be_published)
    expect(flash[:alert]).to(eq(I18n.t("changelog.admin.below_newest", version: "4.5", newest: "5.0")))
  end

  it "answers a broken pop-up switch with the form, not an error" do
    post(admin_changelog_releases_path, params: form(announce: ""))

    expect(response).to(have_http_status(:unprocessable_content))
    expect(ChangelogRelease.count).to(eq(0))
  end

  it "unpublishes back to draft, which can then be deleted, while a published release cannot" do
    release = create(:changelog_release, :published)

    delete(admin_changelog_release_path(release))
    expect(release.reload).to(be_published)

    patch(admin_changelog_release_path(release), params: form(version: release.version, step: "unpublish"))
    expect(release.reload).to(be_draft)
    expect(release.published_at).to(be_nil)
    expect(cloudflare).to(have_received(:purge).once)

    delete(admin_changelog_release_path(release))
    expect(response).to(redirect_to(admin_changelog_releases_path))
    expect(ChangelogRelease.exists?(release.id)).to(be(false))
  end

  describe "preview" do
    let(:release) do
      create(
        :changelog_release,
        texts: {
          "ru" => {"heading" => "Полтора года", "items" => "Первое\nВторое"},
          "en" => {"items" => "English line"}
        }
      )
    end

    it "shows a draft in the real dialog, in the chosen language, and marks nothing seen" do
      admin.update_column(:changelog_seen_version, nil)

      get(preview_admin_changelog_release_path(release, lang: "ru"))

      expect(response).to(have_http_status(:ok))
      expect(Nokogiri::HTML(response.body).css("dialog[data-controller='changelog']").size).to(eq(1))
      expect(response.body).to(
        include("Полтора года", "Второе", "Что нового", "href=\"/ru/changelog\"")
      )
      expect(response.body).not_to(include("data-changelog-url-value", "turbo-frame id=\"changelog\""))
      expect(admin.reload.changelog_seen_version).to(be_nil)
    end

    it "renders an item link in the previewed language" do
      release.update!(
        texts: {
          "ru" => {"items" => "[Учебник](/course): уроки"},
          "en" => {"items" => "[Course](/course): lessons"}
        }
      )

      get(preview_admin_changelog_release_path(release, lang: "ru"))

      expect(response.body).to(match(%r{href="/ru/course">Учебник</a>: уроки}))
      expect(response.body).not_to(include("[Учебник]"))
    end

    it "places the draft among the published history, where its version puts it" do
      create(
        :changelog_release,
        :published,
        version: "0.1",
        texts: Locales::STORED.to_h { |key| [key, {"items" => "Old history line"}] }
      )
      create(
        :changelog_release,
        :published,
        version: "99.0",
        texts: Locales::STORED.to_h { |key| [key, {"items" => "Newer history line"}] }
      )

      get(preview_admin_changelog_release_path(release, lang: "en"))

      body = response.body
      expect(body).to(include("Newer history line", "English line", "Old history line"))
      expect(body.index("Newer history line")).to(be < body.index("English line"))
      expect(body.index("English line")).to(be < body.index("Old history line"))
    end

    it "is reached by saving from the form" do
      patch(admin_changelog_release_path(release), params: form(version: release.version, step: "preview"))

      expect(response).to(redirect_to(preview_admin_changelog_release_path(release)))
      expect(release.reload).to(be_draft)
    end
  end
end
