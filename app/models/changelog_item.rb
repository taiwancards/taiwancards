# frozen_string_literal: true

class ChangelogItem
  PATH = %r{/[^/\\()\[\][:space:][:cntrl:]][^\\()\[\][:space:][:cntrl:]]*}
  LINK = /\[([^\[\]\n]*[^\[\][:space:]][^\[\]\n]*)\]\((#{PATH})\)/

  Part = Data.define(:text, :path) do
    def link? = !path.nil?

    def href(locale = I18n.locale) = Locales.prefixable?(path) ? Locales.swap(path, locale) : path
  end

  attr_reader :parts

  def initialize(line)
    @parts = split(line.to_s)
  end

  def plain = parts.map(&:text).join

  private

  def split(line)
    found = []
    rest = line
    while (match = LINK.match(rest))
      found << Part.new(text: match.pre_match, path: nil)
      found << Part.new(text: match[1], path: match[2])
      rest = match.post_match
    end

    (found << Part.new(text: rest, path: nil)).reject { |part| part.text.empty? }
  end
end
