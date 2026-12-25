# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Age question before the intimate words" do
  let(:gated) { "/en/everyday?area=intimacy" }

  before do
    collection = Collection.create!(kind: :everyday, name: "Everyday", position: 1)
    {"做愛" => %w[intimacy], "奶頭" => %w[intimacy health], "懶叫" => %w[intimacy], "同志" => %w[lgbt]}.each_with_index do |
        (text, domains),
        at
      |
      placements = domains.map { |domain| {"domain" => domain, "tier" => 1, "origin" => "hokkien"} }
      word = create(
        :lexeme,
        kind: :word,
        text:,
        meanings: {"en" => "x"},
        data: {"placements" => placements, "origin" => "hokkien", "tier" => 1}
      )
      collection.add_lexeme(word, position: at)
    end
  end

  context("for a guest", :no_auth) do
    it "asks once, remembers the answer and never shares the page" do
      get(gated)
      expect(response.body).to(include(I18n.t("age.question")))
      expect(response.body).not_to(include("做愛"))
      expect(response.headers["Cache-Control"]).not_to(include("public"))

      post(age_confirmation_path)
      expect(response).to(redirect_to(gated))
      follow_redirect!
      expect(response.body).to(include("做愛"))
      expect(response.headers["Cache-Control"]).not_to(include("public"))

      get(gated)
      expect(response.body).to(include("做愛"))
    end

    it "shows other topics to someone under 18 and keeps asking" do
      get(everyday_path(area: "intimacy", age: "under"))
      expect(response.body).to(include(I18n.t("age.under.title"), everyday_path(area: "health")))
      expect(response.body).not_to(include("做愛"))

      get(gated)
      expect(response.body).to(include(I18n.t("age.question")))
    end

    it "answers the question to an address with a format too" do
      get("/en/everyday.json?area=intimacy")

      expect(response).to(have_http_status(:ok))
      expect(response.body).to(include(I18n.t("age.question")))
    end

    it "leaves the intimate words out of the open pages" do
      [everyday_path, everyday_path(origin: "hokkien")].each do |path|
        get(path)
        expect(response).to(have_http_status(:ok))
        expect(response.body).not_to(match(/做愛|懶叫/), path)
      end

      expect(response.body).to(include("奶頭"))
      expect(response.body).not_to(include(I18n.t("everyday.domains.intimacy")))

      get(everyday_path(area: "lgbt"))
      expect(response.body).to(include("同志"))
    end
  end

  it "asks an account once and for all" do
    get(gated)
    expect(response.body).to(include(I18n.t("age.question")))

    post(age_confirmation_path)

    expect(current_user.reload).to(be_adult)
    get(gated)
    expect(response.body).to(include("做愛"))
  end
end
