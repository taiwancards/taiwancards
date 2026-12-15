# frozen_string_literal: true

module Returning
  extend ActiveSupport::Concern

  private

  def remember_return_path(path)
    session[:return_to] = path if own_path?(path)
  end

  def take_return_path
    path = session.delete(:return_to)
    path if own_path?(path)
  end

  def referring_path
    uri = URI.parse(request.referer.to_s)
    return nil unless uri.host.nil? || uri.host == request.host

    [uri.path.presence, uri.query].compact.join("?").presence
  rescue URI::InvalidURIError
    nil
  end

  def path_behind_gate(address)
    uri = URI.parse(address.to_s)
    return nil unless uri.host.nil? || uri.host == request.host
    return nil unless Locales.strip(uri.path.to_s) == Locales.strip(login_examples_path)

    Rack::Utils.parse_query(uri.query)["return_to"].to_s
  rescue URI::InvalidURIError
    nil
  end

  def own_path?(path)
    return false if path.blank? || !path.start_with?("/") || path.start_with?("//")

    !Locales.strip(path).start_with?(Locales.strip(login_path))
  end
end
