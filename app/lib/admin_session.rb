# frozen_string_literal: true

module AdminSession
  def self.matches?(request)
    id = Array(request.cookie_jar.signed[Authentication::SIGN_IN]).first
    id.present? && User.find_by(id:)&.admin? == true
  end
end
