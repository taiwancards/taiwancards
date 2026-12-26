# frozen_string_literal: true

module Huayu
  class Naturalization
    BANK = JsonData.new("huayu/naturalization_bank.json")
    ROUTES = JsonData.new("huayu/naturalization_routes.json")
    BANKS = %w[written oral].freeze
    TEST_SIZE = 20
    POINTS = 5
    PASS_MARKS = {ordinary: 70, other: 60, senior: 50}.freeze
    HAN = /\p{Han}/

    Topic = Data.define(:id, :names, :questions) do
      def zh = names["zh"]

      def name(locale = I18n.locale) = Locales.pick(names, locale)
    end

    Question = Data.define(:bank, :number, :topic, :text, :options, :key, :images, :answer) do
      def id = "#{bank[0]}#{number}"

      def notes = Naturalization.notes_for(id)

      def texts = [text, answer, *(options if images.empty?)].compact

      def option(number) = options[number - 1]

      def print_differences = Naturalization.print_differences(texts)
    end

    Mark = Data.define(:answers) do
      def questions = answers.keys.map { |number| Naturalization.find("written", number) }

      def correct?(question) = answers[question.number] == question.key

      def right = questions.count { |question| correct?(question) }

      def points = right * POINTS

      def passed?(route) = points >= PASS_MARKS.fetch(route)

      def missed = questions.reject { |question| correct?(question) }
    end

    class << self
      def edition = BANK.value.fetch("edition")

      def checked_on = Date.iso8601(ROUTES.value.fetch("checked_on"))

      def bank_sources = BANK.value.fetch("sources")

      def routes = ROUTES.value.fetch("routes")

      def steps = ROUTES.value.fetch("steps")

      def sections = ROUTES.value.fetch("sections")

      def source(key) = ROUTES.value.fetch("sources").fetch(key)

      def questions(bank) = built.fetch(bank)

      def find(bank, number) = questions(bank)[number - 1]

      def topics(bank)
        grouped = questions(bank).group_by(&:topic)
        BANK.value.fetch("topics").filter_map do |raw|
          Topic.new(id: raw["id"], names: raw.except("id"), questions: grouped[raw["id"]]) if grouped.key?(raw["id"])
        end
      end

      def draw(random: Random.new) = questions("written").sample(TEST_SIZE, random:)

      def mark(submitted)
        answers = submitted.to_h { |number, choice| [number.to_i, choice.to_i] }
        if answers.size != TEST_SIZE || answers.keys.any? { |number| !number.between?(1, questions("written").size) }
          return
        end

        Mark.new(answers:)
      end

      def notes_for(id) = notes.fetch(id, [])

      def print_differences(texts)
        printed = BANK.value.fetch("official_zhuyin")
        texts
          .flat_map { |text| words(text) }
          .flat_map { |word, zhuyin| word.scan(HAN).zip(zhuyin.split) }
          .uniq
          .filter_map { |char, said|
            [char, printed[char], said] if printed.key?(char) && differs?(printed[char], said)
          }
      end

      def tokens(texts, locale: I18n.locale)
        texts = texts.uniq
        cuts = texts.map { |text| words(text) }
        analyzed = TextAnalyzer.new(locale:).analyze_cuts(cuts.map { |cut| cut.map(&:first) })
        texts.zip(cuts, analyzed).to_h { |text, cut, tokens| [text, read(text, cut, tokens)] }
      end

      def route_texts
        [
          *(routes + sections).flat_map { |group| [group["name"]["zh"], *group["items"].pluck("zh")] },
          *steps.flat_map { |step| [step["name"]["zh"], step["office"]["zh"], step["zh"]] }
        ]
      end

      private

      def words(text) = BANK.value.fetch("words")[text] || ROUTES.value.fetch("words").fetch(text)

      def differs?(printed, said)
        printed != said &&
          (said.start_with?("˙") == printed.start_with?("˙") || said == "ㄇㄚˇ")
      end

      def read(text, cut, tokens)
        tones = SpokenTones.across(text, cut.map { |word, zhuyin| [word, {"zhuyin" => zhuyin}] })
        tokens.zip(cut, tones).map do |token, (_, zhuyin), spoken|
          next token.with(kind: :literal, lexeme: nil, chars: []) if zhuyin.empty?

          known = token.lexeme&.reading_set&.find { |reading| reading["zhuyin"] == zhuyin }
          token.with(said: known || {"zhuyin" => zhuyin}, tones: spoken)
        end
      end

      def built
        raw = BANK.value
        @built = nil unless raw.equal?(@raw)
        @raw = raw
        @built ||= BANKS.index_with { |bank| raw.fetch(bank).map { |row| question(bank, row) } }
      end

      def notes
        BANK.value.fetch("notes").each_with_object({}) do |note, found|
          note["questions"].each { |id| (found[id] ||= []) << note }
        end
      end

      def question(bank, row)
        Question.new(
          bank:,
          number: row["n"],
          topic: row["topic"],
          text: row["q"],
          options: row.fetch("options", []),
          key: row["key"],
          images: row.fetch("images", []),
          answer: row["a"]
        )
      end
    end
  end
end
