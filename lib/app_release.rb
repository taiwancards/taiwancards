# frozen_string_literal: true

require "pathname"

module AppRelease
  FILE = Pathname.new(__dir__).join("..", "REVISION").expand_path
  LOCAL = "local"

  module_function

  def id
    @id ||= stamped || ENV["RENDER_GIT_COMMIT"].to_s.strip.then { |commit| commit.empty? ? LOCAL : commit }
  end

  def stamped
    return nil unless FILE.exist?

    text = FILE.read.strip
    text.empty? ? nil : text
  end

  def forget! = @id = nil
end
