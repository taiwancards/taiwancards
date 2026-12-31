# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Undoing a study answer" do
  let(:turbo) { {"Accept" => "text/vnd.turbo-stream.html"} }

  before do
    3.times { |n| create(:lexeme, :character, text: [0x4E00 + n].pack("U"), data: {"moe_index" => n + 1}) }
  end

  def shown(name) = Nokogiri::HTML5.fragment(response.body).at_css("[name='#{name}']")&.[]("value")

  def token = Nokogiri::HTML5.fragment(response.body).at_css("form[action$='/study/undo'] [name='token']")&.[]("value")

  def answer(rating)
    card = {lexeme_id: shown("lexeme_id"), facet: shown("facet")}
    post("/study/review", params: card.merge(rating:, elapsed_ms: 900), headers: turbo)
    card
  end

  def memory(card) = LexemeMemory.find_by!(lexeme_id: card[:lexeme_id], facet: card[:facet])

  def schedule(card) = memory(card).attributes.slice(*Study::Undo::FIELDS)

  it "brings the card back with the schedule it had" do
    get("/study", params: {mode: "cram", size: 3})
    before = schedule({lexeme_id: shown("lexeme_id"), facet: shown("facet")})
    card = answer("again")
    expect(memory(card).reps).to(eq(1))

    post("/study/undo", params: {token:}, headers: turbo)

    expect(schedule(card)).to(eq(before))
    expect(LexemeReview.count).to(eq(0))
    expect(shown("lexeme_id")).to(eq(card[:lexeme_id]))
    expect(token).to(be_nil)
  end

  it "keeps the earlier answers when the same card is answered twice" do
    get("/study", params: {mode: "cram", size: 3})
    card = answer("hard")
    memory(card).then { |row| Lexemes::ReviewProcessor.new.call(row, rating: "good") }
    stale = token

    post("/study/undo", params: {token: stale}, headers: turbo)

    expect(memory(card).reps).to(eq(2))
    expect(LexemeReview.count).to(eq(2))
  end

  it "does nothing with another learner's token or a forged one" do
    get("/study", params: {mode: "cram", size: 3})
    answer("good")
    foreign = token
    sign_in(create(:user))

    [foreign, "forged"].each { |value| post("/study/undo", params: {token: value}, headers: turbo) }

    expect(response).to(have_http_status(:ok))
    expect(LexemeReview.count).to(eq(1))
  end
end
