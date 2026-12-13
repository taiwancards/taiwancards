# frozen_string_literal: true

module Research
  module Copy
    FILE = Rails.root.join("config/research_copy.yml")
    EDITIONS = YAML.load_file(FILE, aliases: true, freeze: true)

    def self.for(edition) = EDITIONS.fetch(edition.to_s)
  end
end
