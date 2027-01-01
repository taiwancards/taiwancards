# frozen_string_literal: true

class SignInCode < ApplicationRecord
  LENGTH = 6
  LIFETIME = 15.minutes
  ATTEMPTS = 5
  COOLDOWN = 1.minute
  PER_ADDRESS = 5
  KEPT = 1.day
  EMAIL_LIMIT = 254

  normalizes :email, with: -> (email) { email.to_s.strip.downcase }

  scope :recent, -> (now = Time.current) { where(created_at: (now - KEPT)..) }

  def self.address(value)
    email = value.to_s.strip.downcase
    email if email.length <= EMAIL_LIMIT && email.match?(URI::MailTo::EMAIL_REGEXP)
  end

  def self.prune(now = Time.current) = where(created_at: ...(now - KEPT)).delete_all

  def self.issue(email, known: false, now: Time.current)
    prune(now)
    sent = recent(now).where(email:)
    return :wait if sent.exists?(created_at: (now - COOLDOWN)..)
    return :limit if sent.count >= PER_ADDRESS
    return :busy if MailQuota.left(now).zero?
    return :busy if !known && recent(now).count >= MailSettings.sign_in_daily_limit

    code = format("%0#{LENGTH}d", SecureRandom.random_number(10 ** LENGTH))
    create!(email:, digest: digest(email, code), created_at: now)
    code
  end

  def self.redeem(email, code, now: Time.current)
    entry = where(email:).order(created_at: :desc, id: :desc).first
    return false unless entry

    typed = code.to_s.gsub(/\D/, "")
    entry.with_lock do
      next false unless entry.open?(now)

      entry.increment!(:attempts)
      next false unless ActiveSupport::SecurityUtils.secure_compare(entry.digest, digest(email, typed))

      entry.update!(used_at: now)
    end
  end

  def self.digest(email, code)
    OpenSSL::HMAC.hexdigest("SHA256", key, "#{email}\n#{code}")
  end

  def self.key = Rails.application.key_generator.generate_key("sign_in_code", 32)

  def open?(now = Time.current)
    used_at.nil? && attempts < ATTEMPTS && created_at > now - LIFETIME
  end
end
