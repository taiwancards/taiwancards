# frozen_string_literal: true

class ReminderMailer < ActionMailer::Base
  include MailLinking

  layout "reminder_mailer"

  PAGES = %w[
    exams course pronunciation practice_zhuyin copybook desks graded dict everyday culture laws phrases kanji
  ].freeze

  def nudge(delivery)
    @delivery = delivery
    letter = Reminders::Letter.new(delivery)
    link_mail_to(user: delivery.user, list: "reminders", letter: delivery.trigger, delivery:)
    I18n.with_locale(delivery.locale) do
      @key = letter.key
      @vars = letter.vars
      @click_url = open_url(delivery.path)
      @schedule_url = open_url(profile_url(locale: I18n.locale, anchor: "reminders", only_path: true))
      @settings_url = open_url(profile_url(locale: I18n.locale, anchor: "mail", only_path: true))
      @off_url = unsubscribe_all_url
      @subject = letter.subject
      @lead = letter.lead
      @button = letter.button
      @features = welcome_features if letter.welcome?
      headers["List-Unsubscribe"] = "<#{@off_url}>"
      headers["List-Unsubscribe-Post"] = "List-Unsubscribe=One-Click"

      mail(
        to: delivery.user.email,
        from: email_address_with_name(MailSettings.from_address, t("newsletters.mail.from_name")),
        reply_to: MailSettings.reply_to,
        subject: @subject,
        template_name: letter.welcome? ? "welcome" : "nudge"
      )
    end
  end

  private

  def welcome_features
    t("#{@key}.features").map do |feature|
      page = PAGES.fetch(PAGES.index(feature[:page]))
      feature.merge(url: open_url(public_send("#{page}_url", locale: I18n.locale, only_path: true)))
    end
  end
end
