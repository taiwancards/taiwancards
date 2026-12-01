# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Start dispatch" do
  it "starts a complete beginner on the sounds, never on a pre-course lesson" do
    expect(desk_start_path).to(eq(zhuyin_training_path))
  end

  it "goes to cards once the track and the roadmap are behind the beginner" do
    finish_starter(@authenticated_user)
    Onboarding::Path.new(@authenticated_user).steps.each { |step| @authenticated_user.mark_path_step!(step[:key]) }

    expect(desk_start_path).to(eq(study_path(mode: "today")))
  end

  it "sends someone with a level straight to cards, skipping phonetics" do
    @authenticated_user.update!(prefs: {"level" => "3"})

    expect(desk_start_path).to(eq(study_path(mode: "today")))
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
