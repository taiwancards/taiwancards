# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Progress import" do
  let!(:lexeme) { create(:lexeme, kind: :word, text: "學校") }

  def upload(content)
    Rack::Test::UploadedFile.new(StringIO.new(content), "application/json", original_filename: "progress.json")
  end

  it "restores an exported file after the progress was wiped" do
    memory = Lexemes::Activator.new(user: current_user).activate(lexeme, :recognition)
    Lexemes::ReviewProcessor.new.call(memory, rating: "good")
    stability = memory.reload.stability
    get("/profile/export.json")
    exported = response.body
    delete("/profile/reset")
    expect(current_user.lexeme_memories.count).to(eq(0))

    post("/profile/import", params: {file: upload(exported)})

    expect(response).to(redirect_to(profile_path))
    expect(flash[:notice]).to(eq(I18n.t("auth.import_done", memories: 1, reviews: 1, skipped: 0)))
    restored = current_user.lexeme_memories.find_by(lexeme:)
    expect(restored.stability).to(be_within(1e-6).of(stability))
    expect(restored.reps).to(eq(1))
    expect(current_user.lexeme_reviews.count).to(eq(1))
  end

  it "asks for a file when none was chosen" do
    post("/profile/import")

    expect(response).to(redirect_to(profile_path))
    expect(flash[:alert]).to(eq(I18n.t("auth.import_no_file")))
  end

  it "rejects a file that is not a progress export" do
    post("/profile/import", params: {file: upload("not json")})

    expect(response).to(redirect_to(profile_path))
    expect(flash[:alert]).to(eq(I18n.t("auth.import_bad")))
    expect(current_user.lexeme_memories.count).to(eq(0))
  end

  it "restores the rest of a file whose exam date has passed" do
    plan = {"target_level" => "B1", "target_date" => "2020-01-01"}
    lesson = {"slug" => "hello", "score" => 3, "total" => 4, "completed_at" => "2026-01-02T00:00:00Z"}

    post("/profile/import",
         params: {file: upload(JSON.generate("study_plans" => [plan], "course_completions" => [lesson]))})

    expect(flash[:notice]).to(eq(I18n.t("auth.import_done", memories: 0, reviews: 0, skipped: 1)))
    expect(StudyPlan.where(user: current_user)).to(be_empty)
    expect(CourseCompletion.owned_by(current_user).finished.pluck(:slug, :score)).to(eq([["hello", 3]]))
  end

  it "refuses a file larger than any real export without reading it" do
    stub_const("ProfilesController::MAX_IMPORT_BYTES", 64)
    payload = {"memories" => [{"kind" => "word", "text" => "學校", "facet" => "recognition"}], "padding" => "x" * 64}

    post("/profile/import", params: {file: upload(JSON.generate(payload))})

    expect(response).to(redirect_to(profile_path))
    expect(flash[:alert]).to(eq(I18n.t("auth.import_bad")))
    expect(current_user.lexeme_memories.count).to(eq(0))
  end

  it "does not let a file clear the account for restricted content" do
    post("/profile/import", params: {file: upload(JSON.generate("settings" => {"restricted_content" => true}))})

    expect(current_user.reload.restricted_access?).to(be(false))
  end

  it "accepts a full-size export of a heavy learner" do
    expect(ProfilesController::MAX_IMPORT_BYTES).to(be >= 20.megabytes)
  end
end
