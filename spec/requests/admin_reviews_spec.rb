# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin reviews" do
  let(:learner) { create(:user, email: "learner@example.com") }
  let(:ren) { create(:lexeme, :character, text: "人") }
  let(:word) { create(:lexeme, text: "資料") }
  let(:day) { Date.new(2026, 11, 10) }

  def review(user:, lexeme:, rating: :good, on: day, minute: 0)
    memory = LexemeMemory.find_or_create_by!(user:, lexeme:)
    LexemeReview.create!(
      lexeme_memory: memory,
      lexeme:,
      user:,
      rating: Fsrs::Scheduler::RATINGS.fetch(rating),
      reviewed_at: on.in_time_zone.change(hour: 9, min: minute),
      reviewed_on: on
    )
  end

  it "sends a visitor and a non-admin away like every other admin page" do
    get(admin_reviews_path)
    expect(response).to(redirect_to(root_path))

    sign_in(create(:user))
    get(admin_reviews_path)
    expect(response).to(redirect_to(root_path))
    get(admin_reviews_path(user: learner.id))
    expect(response).to(redirect_to(root_path))
  end

  it "shows each active day with its learners and the cards they swiped, linked to the dictionary" do
    sign_in(create(:user, :admin))
    review(user: learner, lexeme: ren, rating: :again)
    review(user: learner, lexeme: ren, minute: 5)
    review(user: learner, lexeme: word, minute: 10)
    review(user: create(:user), lexeme: word, on: day - 2)
    review(user: create(:user), lexeme: ren, on: day - 3)
    LexemeReview.where(reviewed_on: day - 3).update_all(user_id: nil)

    get(admin_reviews_path)

    expect(response).to(have_http_status(:ok))
    body = response.body
    expect(body).to(include(I18n.t("admin.reviews.title"), learner.display_name, I18n.t("admin.reviews.deleted")))
    expect(body).to(include("id=\"day-2026-11-10\"", "id=\"day-2026-11-08\"", "id=\"day-2026-11-07\""))
    expect(body).not_to(include("id=\"day-2026-11-09\""))
    expect(body).to(include(character_path("人"), dict_entry_path("資料"), "lang=\"zh-TW\"", "×2"))
    expect(body).to(include(AdminHelper::REVIEW_OUTCOME_CLASSES.fetch("failed")))
    expect(body).to(include(I18n.t("admin.reviews.kinds.character"), I18n.t("admin.reviews.kinds.word")))
    expect(body).to(include(admin_reviews_path(user: learner.id), admin_user_path(learner)))
    expect(body).to(include(admin_reviews_path(user: Admin::ReviewLog::DELETED)))
  end

  it "shows one learner with a summary and only that learner's days" do
    sign_in(create(:user, :admin))
    review(user: learner, lexeme: ren, rating: :again)
    review(user: learner, lexeme: ren, minute: 5)
    review(user: create(:user, email: "other@example.com"), lexeme: word, on: day - 1)

    get(admin_reviews_path(user: learner.id))

    expect(response).to(have_http_status(:ok))
    body = response.body
    headings = %w[days_active frequent failed].map { |key| ERB::Util.html_escape(I18n.t("admin.reviews.#{key}")) }
    expect(body).to(include(*headings))
    expect(body).to(include(admin_user_path(learner), "id=\"day-2026-11-10\""))
    expect(body).not_to(include("id=\"day-2026-11-09\""))
    expect(body).not_to(include(dict_entry_path("資料")))
  end

  it "filters by date, facet and learner, and pages by day" do
    sign_in(create(:user, :admin))
    10.times { |n| review(user: learner, lexeme: ren, on: day - n) }

    get(admin_reviews_path(from: (day - 1).iso8601, to: day.iso8601))
    expect(response.body.scan(/id="day-/).size).to(eq(2))

    get(admin_reviews_path(facet: "writing"))
    expect(response.body).to(include(I18n.t("admin.reviews.empty")))

    get(admin_reviews_path(from: "not-a-date", user: "nobody"))
    expect(response.body.scan(/id="day-/).size).to(eq(Admin::ReviewsController::PER_PAGE))

    get(admin_reviews_path(page: 2))
    expect(response.body.scan(/id="day-/).size).to(eq(10 - Admin::ReviewsController::PER_PAGE))
    expect(response.body).to(include("id=\"day-2026-11-01\""))
  end

  it "collapses a long day behind a details element" do
    sign_in(create(:user, :admin))
    cards = create_list(:lexeme, AdminHelper::REVIEW_CHIPS_VISIBLE + 3, :character)
    cards.each_with_index { |card, n| review(user: learner, lexeme: card, minute: n % 60) }

    get(admin_reviews_path)

    expect(response.body).to(include("<details", I18n.t("admin.reviews.more", count: 3)))
  end

  it "is linked from the users list and the learner's page" do
    sign_in(create(:user, :admin))
    learner

    get(admin_users_path)
    expect(response.body).to(include(admin_reviews_path(user: learner.id)))

    get(admin_user_path(learner))
    expect(response.body).to(include(admin_reviews_path(user: learner.id), I18n.t("admin.reviews.open")))
  end

  it "applies the member's own permissions while impersonating" do
    sign_in(create(:user, :admin))
    post(admin_impersonate_path(learner))

    get(admin_reviews_path)

    expect(response).to(redirect_to(root_path))
  end

  it "shows the lesson ratings by lesson and the mistakes learners reported, with who and where" do
    sign_in(create(:user, :admin))
    lesson = Huayu::CourseLessons.lessons.first
    CourseFeedback.keep(user: learner, slug: lesson.slug, rating: "unclear", report: "The second line has a typo.")
    CourseFeedback.keep(user: create(:user), slug: lesson.slug, rating: "unclear")
    CourseFeedback.keep(user: create(:user), slug: lesson.slug, rating: "clear")

    get(admin_reviews_path)

    page = Nokogiri::HTML(response.body)
    row = page.css("table tbody tr").find { |tr| tr.at_css("a")&.[]("href")&.end_with?("/course/#{lesson.slug}") }
    expect(row.css("td.tabular-nums").map(&:text)).to(eq(%w[1 0 2]))
    expect(page.text).to(include("The second line has a typo.", learner.display_name))
  end

  it "has no lesson section while nobody rated a lesson" do
    sign_in(create(:user, :admin))

    get(admin_reviews_path)

    expect(response.body).not_to(include(I18n.t("admin.reviews.lessons.title")))
  end
end
