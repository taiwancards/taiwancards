# frozen_string_literal: true

require "rails_helper"

RSpec.describe ReminderMailer do
  let(:user) { create(:user) }

  %w[welcome first_cards due_cards still_due scheduled].product(%w[en ru]).each do |trigger, locale|
    it "writes the #{trigger} letter in #{locale} with a way out" do
      count = %w[welcome first_cards].include?(trigger) ? 0 : 21
      delivery = ReminderDelivery.create!(user:, trigger:, count:, path: "/#{locale}/desk", locale:)
      mail = described_class.nudge(delivery)
      html = mail.html_part.body.to_s

      expect(mail.subject).to(be_present.and(satisfy { |subject| subject.exclude?("translation missing") }))
      expect(html).not_to(include("translation missing"))
      expect(html).to(include("/l/", "/u/"))
      expect(mail.text_part.body.to_s).to(include("/u/", "/l/"))
      expect(html).to(include("21")) if count.positive?
      expect(MailLink.where(user:).pluck(:target)).to(include("/#{locale}/profile#reminders"))
    end
  end

  it "opens the welcome letter with links to real pages of the reader's own edition" do
    Locales::ALL.each do |locale|
      delivery = ReminderDelivery.create!(user:, trigger: "welcome", count: 0, path: "/#{locale}/desk", locale:)
      mail = described_class.nudge(delivery)
      html = mail.html_part.body.to_s
      features = I18n.t("reminders.mail.welcome.features", locale:)
      targets = MailLink.where(user:, delivery:).pluck(:target)

      expect(features.size).to(be >= 10)
      texts = I18n.t(%w[promise catch], scope: "reminders.mail.welcome", locale:).flatten
      expect(html).to(include(*texts.map { |text| ERB::Util.html_escape(text) }))
      expect(features.pluck(:page).uniq.size).to(eq(features.size))
      features.each { |feature| expect(html).to(include(ERB::Util.html_escape(feature[:title]))) }
      routes = Rails.application.routes.url_helpers
      pages = features.map { |feature| routes.public_send("#{feature[:page]}_path", locale:) }
      expect(targets).to(include(*pages))
      expect(pages.include?("/#{locale}/kanji")).to(eq(Locales.kanji_bridge?(locale)))
    end
  end

  it "sends every site link through a one-time link of its own and keeps ids out of them" do
    delivery = ReminderDelivery.create!(user:, trigger: "due_cards", count: 21, path: "/en/study", locale: "en")
    mail = described_class.nudge(delivery)
    html = mail.html_part.body.to_s

    hrefs = html.scan(/href="([^"]+)"/).flatten
    expect(hrefs).to(all(match(%r{\Ahttp://[^/]+/[lu]/[A-Za-z0-9_-]{43}\z})))
    expect(MailLink.where(user:).pluck(:kind, :target)).to(
      contain_exactly(
        ["open", "/en/study"],
        ["open", "/en/profile#reminders"],
        ["open", "/en/profile#mail"],
        ["unsubscribe", ""]
      )
    )
    expect(hrefs.join).not_to(include("#{delivery.id}/", "user"))
    expect(mail["List-Unsubscribe"].to_s).to(include("/u/"))
  end
end
