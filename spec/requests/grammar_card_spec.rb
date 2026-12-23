# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Grammar cards in a sitting" do
  it "renders the pattern, its formula and the explanation on the back" do
    lexeme = create(
      :lexeme,
      kind: :grammar,
      text: "繫動詞",
      meanings: {"en" => "是 — the verb \"to be\" between two nouns"},
      data: {"tbcl_grade" => 1, "grammar_slug" => "shi", "head" => "是", "facets" => ["recognition"]}
    )
    deck = Collection.create!(
      kind: :manual,
      name: "Grammar",
      user: current_user,
      settings: {"facets" => %w[recognition]}
    )
    deck.add_lexeme(lexeme)

    get(study_path(mode: "collection", collection_id: deck.id))

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("the verb &quot;to be&quot;"))
    expect(response.body).to(include("/grammar/shi"))
    expect(Nokogiri::HTML5(response.body).text).to(include("A + 是 + B"))
  end

  it "still renders when the lesson text is not on disk" do
    lexeme = create(
      :lexeme,
      kind: :grammar,
      text: "未知語法點",
      meanings: {"en" => "an unknown pattern"},
      data: {"tbcl_grade" => 1, "grammar_slug" => "no-such-slug", "head" => "未", "facets" => ["recognition"]}
    )
    deck = Collection.create!(
      kind: :manual,
      name: "Grammar",
      user: current_user,
      settings: {"facets" => %w[recognition]}
    )
    deck.add_lexeme(lexeme)

    get(study_path(mode: "collection", collection_id: deck.id))

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("未"))
  end

  describe "asking for an answer" do
    let(:lesson) { Huayu::GrammarLessons.find(slug) }
    let(:slug) { "yinwei-suoyi" }
    let(:lexeme) do
      create(
        :lexeme,
        kind: :grammar,
        text: lesson.pattern,
        meanings: {"en" => lesson.title(:en)},
        data: {"tbcl_grade" => 1, "grammar_slug" => lesson.slug, "head" => lesson.head, "facets" => ["recognition"]}
      )
    end

    let(:deck) do
      Collection.create!(kind: :manual, name: "Grammar", user: current_user, settings: {"facets" => %w[recognition]})
    end

    let(:card) { Nokogiri::HTML(response.body).at_css("[data-swipe-card-target='card']") }
    let(:back) { card.at_css("[data-swipe-card-target='back']") }
    let(:front) { card.dup.tap { |copy| copy.at_css("[data-swipe-card-target='back']").remove } }

    before do
      deck.add_lexeme(lexeme)
      Huayu::GrammarBlanks.new.call
    end

    def review(rating)
      post(
        study_review_path,
        params: {lexeme_id: lexeme.id, facet: "recognition", rating:, session_id: session[:study]["sid"]},
        as: :turbo_stream
      )
    end

    def turn_of(blanked:)
      lesson.examples.index { |example| example.zh.scan(lesson.head).one? == blanked }
    end

    def open_at(turn)
      Lexemes::Activator.new(user: current_user).call(lexeme)
      LexemeMemory.owned_by(current_user).where(lexeme:).update_all(reps: turn)
      get(study_path(mode: "collection", collection_id: deck.id))
    end

    it "blanks the head, gives the translation and keeps the answer for the back" do
      turn = turn_of(blanked: true)
      example = lesson.examples[turn]

      open_at(turn)

      expect(front.text).to(include(example.zh.sub(lesson.head, "＿" * lesson.head.length)))
      expect(front.text).to(include(example.translation(:en)))
      expect(front.text).not_to(include(lesson.head))
      expect(back.text).to(include(example.zh, lesson.title(:en), lesson.formula_for(:en)))
      expect(back.at_css("mark").text).to(eq(lesson.head))
    end

    it "keeps the head on the front of an example where it is part of another word" do
      create(:lexeme, kind: :word, text: "因為")
      stub = lesson.examples.first.with(segments: ["#{lesson.head}他們", "沒有"])
      create(:lexeme, kind: :word, text: "#{lesson.head}他們")
      allow(Huayu::GrammarLessons).to(receive(:find).and_return(lesson.with(examples: [stub])))
      Huayu::GrammarBlanks.new.call

      open_at(0)

      expect(front.text).to(include(lesson.head, stub.zh))
      expect(front.text).not_to(include("＿"))
    end

    it "shows another sentence after a review" do
      get(study_path(mode: "collection", collection_id: deck.id))
      first = card.text
      review("again")
      second = Nokogiri::HTML(response.body).text

      expect(first).to(include(lesson.examples.first.translation(:en)))
      expect(second).to(include(lesson.examples.second.translation(:en)))
      expect(second).not_to(include(lesson.examples.first.translation(:en)))
    end

    context("when the head does not stand in the sentence exactly once") do
      let(:slug) { "separable-verbs" }

      it "keeps the head, the formula and the whole sentence on the front" do
        open_at(turn_of(blanked: false))

        expect(front.text).to(include(lesson.head, lesson.formula_for(:en), lesson.examples.first.zh))
        expect(front.text).to(include(I18n.t("study.ask.grammar")))
        expect(front.text).not_to(include("＿"))
      end
    end
  end
end
