# frozen_string_literal: true

require "rails_helper"

RSpec.describe "A reminder that names the current lesson" do
  let(:user) { create(:user, locale: "en") }
  let(:hello) { Huayu::CourseLessons.find("hello") }

  before { use_course_fixture(CourseTasksFixture::DATA) }

  def deliver
    Reminders::Dispatch
      .new
      .call([Reminders::Planner::Plan.new(user:, trigger: "due_cards", count: 5)])
      .first
  end

  it "leads with the lesson, counts the tasks left and opens it on the saved tab" do
    CourseCompletion.progress(user:, lesson: hello, tab: "grammar", answers: {hello.counted_keys.first => true})
    delivery = deliver
    mail = ReminderMailer.nudge(delivery)
    lead = "You stopped at lesson 1 “Hello, Xiaohua” — 2 tasks left"

    expect(delivery.path).to(eq("/en/course/hello#grammar"))
    expect(mail.subject).to(eq(lead))
    expect(mail.html_part.body.to_s).to(include(lead, "Continue the lesson"))
    expect(mail.text_part.body.to_s).to(start_with(lead))
    expect(MailLink.where(user:).pluck(:target)).to(include("/en/course/hello#grammar"))
  end

  it "writes it in Russian too" do
    user.update!(locale: "ru")
    CourseCompletion.progress(user:, lesson: hello, tab: "text", answers: {})
    mail = ReminderMailer.nudge(deliver)

    expect(mail.subject).to(
      eq("Вы остановились на уроке 1 «Привет» — осталось 3 задания")
    )
  end

  it "stays the plain card letter without a current lesson or once that lesson is done" do
    delivery = deliver
    expect(delivery.path).to(eq("/en/study?mode=daily&size=5"))
    expect(ReminderMailer.nudge(delivery).subject).to(
      eq(I18n.t("reminders.mail.due_cards.subject", count: 5, minutes: Reminders::Schedule.minutes(5)))
    )

    CourseCompletion.progress(user:, lesson: hello, tab: "text", answers: {})
    CourseCompletion.record(user:, slug: "hello", score: 1, total: 6)
    other = deliver
    expect(other.path).not_to(include("/course/"))
    expect(ReminderMailer.nudge(other).html_part.body.to_s).not_to(include("You stopped"))
  end
end
