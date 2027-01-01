# frozen_string_literal: true

class SignInCodeMailer < ActionMailer::Base
  layout false

  def code(email:, code:, locale:)
    I18n.with_locale(locale.presence_in(I18n.available_locales.map(&:to_s)) || I18n.default_locale) do
      @code = code
      @minutes = SignInCode::LIFETIME.in_minutes.to_i
      @subject = t("auth.code.mail.subject", code:)

      mail(
        to: email,
        from: email_address_with_name(MailSettings.from_address, t("newsletters.mail.from_name")),
        reply_to: MailSettings.reply_to,
        subject: @subject
      )
    end
  end
end
