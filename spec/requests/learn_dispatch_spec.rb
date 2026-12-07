# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Start dispatch" do
  it "sends a complete beginner to today's cards, never to a zhuyin page" do
    use_starter_fixture
    @authenticated_user.update!(prefs: {"goal" => "guided", "start_level" => "zero", "language_chosen" => true})

    expect(desk_start_path).to(eq(study_path(mode: "today")))
    expect(Nokogiri::HTML(response.body).at_css("#desk-start").text).to(include(I18n.t("desk.start")))
  end

  it "sends someone with a level straight to cards" do
    @authenticated_user.update!(prefs: {"level" => "3"})

    expect(desk_start_path).to(eq(study_path(mode: "today")))
  end

  it "sends an exam candidate to today's cards" do
    @authenticated_user.update!(prefs: {"goal" => "tocfl", "language_chosen" => true})

    expect(desk_start_path).to(eq(study_path(mode: "today")))
  end

  it "sends a class-goer with decks to their decks" do
    @authenticated_user.update!(prefs: {"goal" => "classes", "language_chosen" => true})
    Collection
      .create!(kind: :manual, name: "Lesson 1", user: @authenticated_user)
      .add_lexeme(create(:lexeme, kind: :word, text: "課本"))

    expect(desk_start_path).to(eq(study_path(mode: "decks")))
  end

  it "offers a class-goer without decks the card for making one" do
    @authenticated_user.update!(prefs: {"goal" => "classes", "language_chosen" => true})

    expect(desk_start_path).to(eq(new_desk_path))
    expect(response.body).to(include(I18n.t("desk.classes.empty_title")))
  end

  it "lays out a learner with no goal who came through a door as a class-goer" do
    @authenticated_user.update!(prefs: {"entry_door" => "words", "language_chosen" => true})

    expect(desk_start_path).to(eq(new_desk_path))
    expect(response.body).to(include(I18n.t("desk.classes.empty_title")))
  end

  it "lets the profile override the level without a placement test" do
    patch("/profile", params: {user: {level: "5"}})

    expect(@authenticated_user.reload.level).to(eq("5"))
    expect(@authenticated_user.level_grade).to(eq(5))
  end

  it "rejects a level outside the known scale" do
    patch("/profile", params: {user: {level: "99"}})

    expect(@authenticated_user.reload.level).to(eq("zero"))
  end
end
