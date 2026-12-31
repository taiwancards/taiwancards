# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Guest access", :no_auth do
  let(:open_pages) do
    %w[
      /characters
      /dict
      /chengyu
      /liangci
      /radicals
      /tocfl
      /tbcl
      /hanzi
      /copybook
      /variants
      /tones
      /practice/zhuyin
      /practice/numbers
      /cangjie
      /cangjie/lessons
      /everyday
      /phrases
      /calendar
      /calendar/festivals
      /laws
      /map
      /metro
      /menu
      /notices
      /naturalization
      /medicine
      /grammar
      /graded
      /handwriting
      /liangci/game
      /practice/drill
      /practice/typing
      /practice/zhuyin-trainer
      /tones/drill
      /syllables
      /names
      /desk
      /doors/words
      /doors/text
      /exams
    ]
  end
    .freeze

  let(:gated_pages) do
    %w[
      /study
      /desks
      /triage
      /practice
      /practice/progress
      /pronunciation
      /writing
      /reader
      /progress
      /progress/history
      /mistakes
      /profile
    ]
  end
    .freeze

  it "opens every reference section without an account" do
    open_pages.each do |path|
      get(path)
      expect(response).to(have_http_status(:ok), "expected #{path} to be open, got #{response.status}")
    end
  end

  it "keeps the search itself behind the login" do
    get("/search", params: {q: "水果"})

    expect(response).to(redirect_to(login_path))
  end

  it "offers no search box to somebody who cannot use it" do
    get("/dict")

    expect(response.body).not_to(include(I18n.t("search.placeholder")))
    expect(response.body).not_to(include(I18n.t("dict.search_placeholder")))
  end

  it "reads a section without an account, but does not walk it word by word" do
    {
      "/dict" => {q: "水果"},
      "/characters" => {q: "水"},
      "/chengyu" => {q: "水果"}
    }.each do |path, query|
      get(path, params: query)
      expect(response).to(redirect_to(login_path), "expected #{path} to gate its query")

      get(path, params: {page: 2})
      expect(response).to(redirect_to(login_path), "expected #{path} to gate its paging")

      get(path)
      expect(response).to(have_http_status(:ok), "expected #{path} itself to stay open")
    end
  end

  it "still browses by level, which is a shelf rather than a query" do
    get("/dict", params: {school: "3"})

    expect(response).to(have_http_status(:ok))
  end

  it "keeps study, practice and settings behind the login" do
    gated_pages.each do |path|
      get(path)
      expect(response).to(redirect_to(login_path), "expected #{path} to require login")
    end
  end

  it "shows no deck or study controls to a guest" do
    entry = create(:lexeme, kind: :word, text: "水果")

    get(dict_entry_path(text: entry.text))

    expect(response).to(have_http_status(:ok))
    expect(response.body).not_to(include("quick_add"))
    expect(response.body).not_to(include("desk-sheet"))
    expect(response.body).not_to(include(new_desk_path))
  end

  it "offers the login button and hides study navigation" do
    get("/dict")

    expect(response.body).to(include(login_path))
    groups = response.parsed_body.css("nav.sticky button").map { |button| button.text.strip }
    expect(groups).to(
      eq(
        %w[study_guest sounds dictionary grammar practice writing exams taiwan].map { |id|
          I18n.t("nav.menu.groups.#{id}")
        }
      )
    )
    expect(response.body).not_to(include("href=\"#{desks_path}\""))
  end

  it "asks crawlers not to index a single example sentence" do
    source = ContentSource.find_by(slug: "corpus") ||
      ContentSource.create!(
        slug: "corpus",
        name: "Corpus",
        attribution: "Corpus.",
        register: :colloquial,
        license_commercial: true,
        enabled: true,
        enabled_for_admins: true
      )
    sentence = create(:lexeme, kind: :sentence, text: "我去學校。", content_sources: [source])

    sign_in(create(:user))
    get("/en/sentences/#{sentence.public_id}")

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("content=\"noindex, follow\" name=\"robots\""))
  end

  it "keeps the reference pages indexable" do
    get("/dict")

    expect(response.body).to(include("content=\"index, follow\" name=\"robots\""))
  end

  it "explains on the login page what stays open and what an account adds, below the sign-in button" do
    get(login_path)
    text = response.parsed_body.at_css("main").text

    %w[login_open login_account login_privacy].each { |key| expect(text).to(include(I18n.t("auth.#{key}"))) }
    expect(text.index(I18n.t("auth.continue_google"))).to(be < text.index(I18n.t("auth.login_open")))
  end
end
