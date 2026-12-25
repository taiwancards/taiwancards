# frozen_string_literal: true

module SharedMarkup
  private

  def shared_partial(partial, *key, shared: true)
    draw = lambda do
      locals = block_given? ? yield : {}
      view_context.render(partial:, locals:)
    end

    return draw.call unless shared && perform_caching && !Offline.rendering?

    ContentCache.fetch_large("markup", partial, I18n.locale, *key) { draw.call.to_str }.html_safe
  end

  def shared_tokens(name)
    ContentCache.fetch_large("tokens", name, I18n.locale) do
      yield
        .flatten
        .reject { |token| token.kind == :literal }
        .to_h { |token| [helpers.analyze_token_key(token), helpers.analyze_token_payload(token)] }
        .to_json
    end
  end
end
