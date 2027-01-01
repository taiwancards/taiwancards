# frozen_string_literal: true

require "rails_helper"

RSpec.describe Newsletter do
  it "writes to every confirmed address that has not unsubscribed, Google or email, and always to the owner" do
    reader = create(:user, google_uid: "g-1")
    by_email = create(:user, google_uid: nil)
    create(:user, google_uid: "g-2", newsletter_unsubscribed_at: 1.day.ago)
    create(:user, google_uid: nil, email_verified_at: nil)
    owner = create(:user, :admin, newsletter_unsubscribed_at: 1.day.ago)

    expect(described_class.recipients).to(contain_exactly(reader, by_email, owner))
  end

  it "narrows the recipients to chosen levels and goals, or to people picked by hand" do
    beginner = create(:user, google_uid: "g-1", prefs: {"goal" => "guided"})
    examinee = create(:user, google_uid: "g-2", prefs: {"goal" => "tocfl", "level" => "3"})
    student = create(:user, google_uid: "g-3", prefs: {"goal" => "classes", "level" => "3"})
    newsletter = described_class.create!

    newsletter.update!(audience: {"mode" => "filtered", "levels" => ["3", ""], "goals" => ["tocfl"]})
    expect(newsletter.audience_recipients).to(contain_exactly(examinee))

    newsletter.update!(audience: {"mode" => "filtered", "levels" => ["zero"], "goals" => []})
    expect(newsletter.audience_recipients).to(contain_exactly(beginner))

    newsletter.update!(audience: {"mode" => "picked", "user_ids" => [student.id.to_s, ""]})
    expect(newsletter.reload.audience).to(include("user_ids" => [student.id]))
    expect(newsletter.audience_recipients).to(contain_exactly(student))
  end

  it "is ready to send only with a subject and text in every language its readers use" do
    create(:user, google_uid: "g-en", locale: "en")
    create(:user, google_uid: "g-ru", locale: "ru")
    newsletter = described_class.create!(subject_en: "News", body_en: "<div>Hi</div>", subject_ru: "Новости")

    expect(newsletter).not_to(be_complete)

    newsletter.update!(body_ru: "<div>Привет</div>")
    expect(newsletter).to(be_complete)

    create(:user, google_uid: "g-vi", locale: "vi")
    expect(newsletter).not_to(be_complete)

    newsletter.update!(subject_vi: "Tin mới", body_vi: "<div>Xin chào</div>")
    expect(newsletter).to(be_complete)
  end

  it "asks for German text once a German reader is in the audience" do
    create(:user, google_uid: "g-de", locale: "de")
    newsletter = described_class.create!(subject_en: "News", body_en: "<div>Hi</div>")

    expect(newsletter.audience_locales).to(eq(["de"]))
    expect(newsletter).not_to(be_complete)

    newsletter.update!(subject_de: "Neuigkeiten", body_de: "<div>Hallo</div>")
    expect(newsletter).to(be_complete)
  end

  it "names a draft by the first subject it has, German last" do
    expect(described_class.new(subject_de: "Neuigkeiten").title).to(eq("Neuigkeiten"))
    expect(described_class.new(subject_de: "Neuigkeiten", subject_vi: "Tin mới").title).to(eq("Tin mới"))
    expect(described_class.new(subject_de: "Neuigkeiten", subject_ru: "Новости").title).to(eq("Новости"))
  end

  it "keeps a German label on a button" do
    newsletter = described_class.create!(buttons: [{"label_de" => "Öffnen", "url" => "/de/desk"}])

    expect(newsletter.buttons_for("de")).to(eq([{label: "Öffnen", url: "/de/desk"}]))
  end

  it "keeps the Indonesian text in the ind columns while the reader's locale stays id" do
    create(:user, google_uid: "g-id", locale: "id")
    newsletter = described_class.create!(subject_en: "News", body_en: "<div>Hi</div>")

    expect(newsletter.audience_locales).to(eq(["id"]))
    expect(newsletter).not_to(be_complete)

    newsletter.update!(subject_ind: "Kabar", preheader_ind: "Singkat", body_ind: "<div>Halo</div>")

    expect(newsletter).to(be_complete)
    expect(described_class.field("subject", "id")).to(eq("subject_ind"))
    expect([newsletter.subject("id"), newsletter.preheader("id")]).to(eq(%w[Kabar Singkat]))
    expect(newsletter.body("id")).to(include("Halo"))
  end

  it "keeps an Indonesian label on a button under label_ind" do
    newsletter = described_class.create!(
      buttons: [{"label_ind" => "Buka", "id" => "stray", "url" => "/id/desk"}]
    )

    expect(newsletter.buttons).to(eq([{"label_ind" => "Buka", "url" => "/id/desk"}]))
    expect(newsletter.buttons_for("id")).to(eq([{label: "Buka", url: "/id/desk"}]))
  end

  it "asks for every language while nobody is in the audience" do
    newsletter = described_class.create!(
      subject_en: "News",
      body_en: "<div>Hi</div>",
      subject_ru: "Новости",
      body_ru: "<div>Привет</div>"
    )

    expect(newsletter.audience_locales).to(eq(Locales::ALL))
    expect(newsletter).not_to(be_complete)
  end

  it "drops buttons whose link is not a web, mail or app address" do
    newsletter = described_class.new(
      buttons: [{"label_en" => "Bad", "url" => "javascript:alert(1)"}, {"label_en" => "Go", "url" => "/en/desk"}]
    )

    expect(newsletter.buttons_for("en")).to(eq([{label: "Go", url: "/en/desk"}]))
  end

  it "keeps at most three buttons and only the fields a button has" do
    newsletter = described_class.create!(
      buttons: Array.new(5) { |i| {"label_en" => "B#{i}", "url" => "/x", "evil" => "1"} }
    )

    expect(newsletter.buttons.size).to(eq(3))
    expect(newsletter.buttons.first.keys).to(contain_exactly("label_en", "url"))
    expect(newsletter.buttons_for("en").first).to(eq(label: "B0", url: "/x"))
    expect(newsletter.buttons_for("ru")).to(be_empty)
  end
end
