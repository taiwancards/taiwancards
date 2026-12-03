# frozen_string_literal: true

require "rails_helper"

RSpec.describe "What a deck drills" do
  let(:deck) { Collection.create!(kind: :manual, name: "Weather", user: current_user) }
  let(:sky) { create(:lexeme, kind: :character, text: "天") }
  let(:air) { create(:lexeme, kind: :character, text: "氣") }
  let(:weather) do
    create(:lexeme, kind: :word, text: "天氣", meanings: {"en" => ["weather", "climate", "the elements"]})
      .tap do |word|
        LexemeLink.create!(parent: word, child: sky, position: 0)
        LexemeLink.create!(parent: word, child: air, position: 1)
      end
  end

  def page = Nokogiri::HTML(response.body)

  def settings(**collection) = patch(my_desk_path(deck), params: {collection:})

  describe "the deck page" do
    it "offers the scope only when the deck has words to take characters from" do
      deck.add_lexemes([sky.id])
      get(my_desk_path(deck))
      expect(page.at_css("input[name='collection[scope]']")).to(be_nil)

      deck.add_lexemes([weather.id])
      get(my_desk_path(deck))
      expect(page.css("input[name='collection[scope]']").map { |input| input["value"] })
        .to(eq(%w[cards cards_and_characters characters]))
      expect(page.at_css("input[name='collection[scope]'][checked]")["value"]).to(eq("cards"))
    end

    it "shows recognition and recall ticked and examples on for a deck never configured" do
      get(my_desk_path(deck))

      ticked = page.css("input[name='collection[facets][]'][checked]").map { |input| input["value"] }
      expect(ticked).to(eq(%w[recognition production]))
      expect(page.at_css("input#desk-examples")["checked"]).to(be_present)
    end
  end

  describe "saving" do
    it "stores the scope, the skills and the examples switch" do
      settings(scope: "cards_and_characters", facets: %w[reading recognition], examples: "0")

      expect(deck.reload.settings).to(
        eq({"facets" => %w[recognition reading], "scope" => "cards_and_characters", "examples" => false})
      )
      expect(flash[:notice]).to(eq(I18n.t("desks.updated")))
    end

    it "drops recall for characters only" do
      settings(scope: "characters", facets: %w[recognition production], examples: "1")

      expect(deck.reload.study_facets).to(eq(%w[recognition]))
      expect(deck.study_settings.scope).to(eq("characters"))
    end

    it "falls back to recognition when nothing chosen applies, and says so" do
      settings(scope: "characters", facets: %w[production], examples: "1")

      expect(deck.reload.study_facets).to(eq(%w[recognition]))
      expect(flash[:notice]).to(eq(I18n.t("desks.updated_fell_back")))
    end

    it "ignores a scope it does not know" do
      settings(scope: "everything", facets: %w[recognition], examples: "1")

      expect(deck.reload.study_settings.scope).to(eq("cards"))
    end
  end

  describe "the study cards" do
    let!(:example) do
      create(:lexeme, :sentence, text: "今天的天氣很好。", meanings: {"en" => "The weather is nice today."})
        .tap do |row|
          SentenceWord.create!(sentence: row, lexeme: weather, gdex: 5)
        end
    end

    before { deck.add_lexemes([weather.id]) }

    it "shows the example and the gapped hint by default" do
      deck.update!(settings: {"facets" => %w[production]})

      get(study_path(mode: "desk", collection_id: deck.id))

      expect(response.body).to(include("今天的＿＿很好。", "The weather is nice today."))
    end

    it "leaves the example out on both sides when the deck turns examples off" do
      deck.update!(settings: {"facets" => %w[production], "examples" => false})

      get(study_path(mode: "desk", collection_id: deck.id))

      expect(response.body).not_to(include("＿＿"))
      expect(response.body).not_to(include("The weather is nice today."))
    end

    it "keeps examples off after a review in a whole-deck run" do
      deck.update!(settings: {"facets" => %w[production recognition], "examples" => false})
      get(study_path(mode: "collection", collection_id: deck.id))

      post(
        study_review_path,
        params: {
          lexeme_id: weather.id,
          facet: page.at_css("input[name='facet']")["value"],
          rating: "good",
          session_id: session[:study]["sid"]
        },
        as: :turbo_stream
      )

      expect(response.body).to(include("weather"))
      expect(response.body).not_to(include("The weather is nice today."))
    end

    it "prints the first sense large and the rest underneath" do
      deck.update!(settings: {"facets" => %w[recognition]})

      get(study_path(mode: "desk", collection_id: deck.id))

      back = page.at_css("[data-swipe-card-target='back']")
      expect(back.at_css(".text-xl:not(.font-medium)").text).to(eq("weather"))
      expect(back.at_css(".text-sm.text-muted-foreground").text).to(eq("climate; the elements"))
    end

    it "studies only the deck's word, both ways, by default" do
      get(study_path(mode: "desk", collection_id: deck.id))

      tokens = Study::Run.resume(session[:study]).send(:all_tokens)
      expect(tokens).to(contain_exactly("#{weather.id}:recognition", "#{weather.id}:production"))
    end
  end
end
