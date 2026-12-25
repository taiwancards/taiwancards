# frozen_string_literal: true

module FormTokens
  private

  def form_authenticity_token(form_options: {})
    key = [real_csrf_token(session), *form_options.values_at(:action, :method)]
    (@form_tokens ||= {})[key] ||= super
  end
end
