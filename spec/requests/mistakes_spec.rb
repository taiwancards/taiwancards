# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Mistakes book" do
  let(:grammar) { Huayu::GrammarLessons.find("shi") }
  let(:pair) { Huayu::WordPairs.find("hui-neng-keyi") }
  let(:lesson) { Huayu::CourseLessons.lessons.find { |row| row.retelling && row.checks.any? } }

  def answer(source, slug, task, correct)
    post("/exercise_answers", params: {source:, slug:, task:, correct:}, as: :json)
  end

  def wrong(source, slug, *tasks)
    ExerciseAnswer.record(user: current_user, source:, slug:, answers: tasks.to_h { |task| [task.key, false] })
  end

  def shown = response.parsed_body.css("[data-task-id]").pluck("data-task-id")

  describe "recording an answer" do
    it "keeps the latest answer to a task" do
      task = grammar.tasks.first.key

      answer("grammar", "shi", task, true)
      answer("grammar", "shi", task, false)

      expect(response).to(have_http_status(:no_content))
      expect(ExerciseAnswer.sole).to(
        have_attributes(user: current_user, source: "grammar", slug: "shi", task:, correct: false)
      )
    end

    it "refuses a task of another lesson, an unknown source and a missing verdict" do
      answer("grammar", "bu", grammar.tasks.first.key, true)
      expect(response).to(have_http_status(:not_found))

      answer("exam", "shi", grammar.tasks.first.key, true)
      expect(response).to(have_http_status(:not_found))

      answer("grammar", "shi", grammar.tasks.first.key, nil)
      expect(response).to(have_http_status(:bad_request))
      expect(ExerciseAnswer.count).to(eq(0))
    end

    it "takes nothing from a guest", :no_auth do
      answer("grammar", "shi", grammar.tasks.first.key, true)

      expect(ExerciseAnswer.count).to(eq(0))
    end
  end

  describe "course answers" do
    it "records each first answer once, so a later repair stays" do
      first, second = lesson.tasks.first(2).map(&:key)

      CourseCompletion.progress(user: current_user, lesson:, tab: "text", answers: {first => false})
      answer("course", lesson.slug, first, true)
      CourseCompletion.progress(user: current_user, lesson:, tab: "text", answers: {first => false, second => false})

      expect(ExerciseAnswer.course.pluck(:task, :correct).to_h).to(eq(first => true, second => false))
    end
  end

  describe "the page" do
    it "says that there is nothing to fix" do
      get("/mistakes")

      expect(response.parsed_body.text).to(include(I18n.t("mistakes.all_clear")))
    end

    it "offers the forgotten words as a session" do
      word = create(:lexeme, kind: :word, text: "錯字")
      memory = LexemeMemory.create!(
        user: current_user,
        lexeme: word,
        facet: :recognition,
        state: :review,
        due_at: 1.day.from_now
      )
      LexemeReview.create!(
        user: current_user,
        lexeme: word,
        lexeme_memory: memory,
        facet: :recognition,
        rating: Fsrs::Scheduler::RATINGS.fetch(:again),
        reviewed_at: 1.hour.ago
      )

      get("/mistakes")

      expect(response.body).to(include("錯字", "/study?mode=mistakes", "Redrill 1 word"))
    end

    it "shows every kind of task in place, newest first, with a way back to its lesson" do
      tasks = [lesson.retelling, lesson.checks.first, lesson.exercises.first]
      wrong("grammar", "shi", grammar.tasks.first)
      travel(1.minute) { wrong("word_pair", pair.slug, pair.exercises.first) }
      travel(2.minutes) { wrong("course", lesson.slug, *tasks) }

      get("/mistakes")

      expect(shown.first(3)).to(match_array(tasks.map(&:key)))
      expect(shown.last(2)).to(eq([pair.exercises.first.key, grammar.tasks.first.key]))
      expect(response.body).to(
        include(grammar_lesson_path("shi"), word_pair_path(pair), course_lesson_path(lesson))
      )
      expect(response.parsed_body.css("[data-controller='answer-log']").pluck("data-answer-log-slug-value")).to(
        eq([lesson.slug, lesson.slug, lesson.slug, pair.slug, "shi"])
      )
    end

    it "drops repaired tasks and tasks that no longer exist" do
      wrong("grammar", "shi", *grammar.tasks)
      ExerciseAnswer.record(user: current_user, source: "grammar", slug: "shi", answers: {"tgone" => false})
      answer("grammar", "shi", grammar.tasks.first.key, true)

      get("/mistakes")

      expect(shown).to(match_array(grammar.tasks.drop(1).map(&:key)))
    end

    it "shows thirty tasks at most and says how many there are" do
      tasks = Huayu::WordPairs.lessons.flat_map { |row| row.exercises.map { |task| [row.slug, task] } }.first(31)
      tasks.each { |slug, task| wrong("word_pair", slug, task) }

      get("/mistakes")

      expect(shown.size).to(eq(30))
      expect(response.body).to(include(I18n.t("mistakes.tasks_newest", shown: 30, total: 31)))
    end
  end

  it "forgets the answers when the progress is reset" do
    wrong("grammar", "shi", grammar.tasks.first)

    delete("/profile/reset")

    expect(ExerciseAnswer.count).to(eq(0))
  end
end
