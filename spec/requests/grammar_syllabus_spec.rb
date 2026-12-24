# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Grammar syllabus", :no_auth do
  it "places a taught point in the official benchmarks and names who publishes them" do
    lesson = Huayu::GrammarLessons.taught.find { |candidate| !candidate.supplementary? }
    point = Huayu::TbclGrammar.find(lesson.id)

    get("/grammar/#{lesson.slug}")

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include(I18n.t("grammar.syllabus.official")))
    expect(response.body).to(include(point.tier))
    expect(response.body).to(include(Huayu::TbclGrammar::ATTRIBUTION))
  end

  it "says plainly when a point is ours rather than the syllabus's" do
    lesson = Huayu::GrammarLessons.taught.find(&:supplementary?)

    get("/grammar/#{lesson.slug}")

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include(I18n.t("grammar.syllabus.beyond")))
  end

  it "agrees with the published benchmarks on every point it claims to share" do
    mismatched = Huayu::GrammarLessons.taught.reject(&:supplementary?).reject do |lesson|
      point = Huayu::TbclGrammar.find(lesson.id)
      point && point.pattern == lesson.pattern && point.level == lesson.level
    end

    expect(mismatched).to(be_empty)
  end
end
