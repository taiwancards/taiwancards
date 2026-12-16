# frozen_string_literal: true

module Site
  module OpenWork
    Home = Data.define(:label, :url)
    Entry = Data.define(:key, :name, :license, :homes)
    Group = Data.define(:key, :entries)

    HOSTS = {
      github: ["GitHub", "https://github.com"],
      rubygems: ["RubyGems", "https://rubygems.org/gems"],
      npm: ["npm", "https://www.npmjs.com/package"],
      pypi: ["PyPI", "https://pypi.org/project"],
      hugging_face: ["Hugging Face", "https://huggingface.co/datasets"]
    }.freeze

    class << self
      def entry(key, name, license = nil, **homes)
        Entry.new(key:, name:, license:, homes: homes.map { |host, path| home(host, path) })
      end

      def entries = GROUPS.flat_map(&:entries)

      private

      def home(host, path)
        label, base = HOSTS.fetch(host)
        Home.new(label:, url: "#{base}/#{path}")
      end
    end

    GROUPS = [
      Group.new(
        key: :app,
        entries: [
          entry(:taiwancards, "taiwancards", "Apache-2.0", github: "taiwancards/taiwancards"),
          entry(:corpora, "corpora", "Apache-2.0", github: "taiwancards/corpora")
        ]
      ),
      Group.new(
        key: :taiwan,
        entries: [
          entry(
            :taiwan_strokes,
            "taiwan-strokes",
            "CC BY-NC-ND 3.0 TW",
            github: "taiwancards/taiwan-strokes",
            npm: "taiwan-strokes"
          ),
          entry(
            :taiwan_phonetics,
            "taiwan-phonetics",
            "MIT",
            github: "taiwancards/taiwan-phonetics",
            rubygems: "taiwan-phonetics",
            npm: "taiwan-phonetics",
            pypi: "taiwan-phonetics"
          ),
          entry(
            :twfilter,
            "twfilter",
            "MIT · Apache-2.0 · OGDL-Taiwan-1.0",
            github: "taiwan-corpora/twfilter",
            rubygems: "twfilter",
            pypi: "twfilter"
          ),
          entry(:twpipeline, "twpipeline", "MIT", github: "taiwan-corpora/twpipeline", rubygems: "twpipeline")
        ]
      ),
      Group.new(
        key: :signal,
        entries: [
          entry(:dsprb, "dsprb", "MIT", github: "taiwancards/dsprb", rubygems: "dsprb"),
          entry(:dtwrb, "dtwrb", "MIT", github: "taiwancards/dtwrb", rubygems: "dtwrb")
        ]
      ),
      Group.new(
        key: :datasets,
        entries: [
          entry(:twsyllables, "twsyllables", "CC BY 4.0", hugging_face: "taiwan-corpora/twsyllables"),
          entry(:twngrams, "twngrams", "CC BY 4.0", hugging_face: "taiwan-corpora/twngrams"),
          entry(
            :twfilter_tables,
            "twfilter-tables",
            "OGDL-Taiwan-1.0 · Apache-2.0 · MIT",
            hugging_face: "taiwan-corpora/twfilter-tables"
          )
        ]
      )
    ].freeze
  end
end
