# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Huayu::CourseLessons reverse index" do
  let(:course) { Huayu::CourseLessons }

  describe "over the whole course file" do
    before do
      course.reset!
      seed_dictionary
    end

    let(:lessons) { course.lessons }
    let(:variant_forms) { Huayu::VariantForms.new(user: nil) }

    def seed_dictionary
      rows = []
      words = course.lessons.flat_map(&:vocabulary).uniq(&:lexeme_key)
      words.flat_map { |word| word.zh.scan(/\p{Han}/) }.uniq.each_with_index do |char, index|
        data = {"etymology" => {"type" => "pictographic"}, "freq_rank" => index}
        rows << {kind: Lexeme.kinds[:character], text: char, data:}
      end

      words.each_with_index do |word, index|
        zh, measure = word.lexeme_key
        if measure
          rows << {kind: Lexeme.kinds[:measure_word], text: zh} unless (index % 5).zero?
          rows << {kind: Lexeme.kinds[:word], text: zh} if zh.length > 1
        elsif zh.length == 1
          rows << {kind: Lexeme.kinds[:word], text: zh} if zh.ord.even?
        else
          twin = Huayu::VariantForms.tai_twins(zh).first
          rows << {kind: Lexeme.kinds[:word], text: (twin && index.odd?) ? twin : zh}
        end
      end

      Lexeme.insert_all!(rows.map { |row| {data: {}, **row} }.uniq { |row| [row[:kind], row[:text]] })
    end

    def present_kinds(text)
      Lexeme.visible_to(nil).where(text:).pluck(:kind)
    end

    def word_target(entry)
      case entry.kind
      when "character"
        [[:character, entry.text], course.taught_character(entry.text)]
      when "measure_word"
        kinds = present_kinds(entry.text) & %w[measure_word character word collocation]
        [[:measure_word, entry.text], course.taught_word([entry.text], page: entry.kind, kinds:)]
      else
        spellings = [entry.text, *variant_forms.spellings(entry.text)].uniq
        kinds = [entry.kind, *(present_kinds(entry.text) & %w[measure_word])]
        [[:word, spellings.sort], course.taught_word(spellings, page: entry.kind, kinds:)]
      end
    end

    it "sends every vocabulary page back to the earliest lesson that links to it" do
      links = Hash.new { |hash, key| hash[key] = [] }
      shown = {}
      lessons.each do |lesson|
        entries = course.lexemes_for(lesson.vocabulary.map { |word| [word.zh, word.pos] })
        lesson.vocabulary.each do |word|
          entry = entries.fetch(word.lexeme_key)
          page, back = word_target(entry)
          links[page] << lesson.number
          shown[page] = back&.number
        end
      end

      wrong = links.filter_map do |page, numbers|
        expected = page.first == :character ? earliest_with_character(page.last) : numbers.min
        [page, shown[page], expected] unless shown[page] == expected && expected <= numbers.min
      end

      expect(links.keys.map(&:first).tally.keys).to(contain_exactly(:word, :character, :measure_word))
      expect(wrong).to(eq([]))
    end

    it "sends every character a lesson shows back to the lesson where it first appears" do
      wrong = lessons.flat_map do |lesson|
        Huayu::LessonCharacters.new(lesson).call.filter_map do |entry|
          shown = course.taught_character(entry.text)
          [lesson.number, entry.text, shown&.number] unless shown == lesson
        end
      end

      expect(wrong).to(eq([]))
    end

    it "sends every grammar point back to the earliest lesson that teaches it" do
      wrong = lessons.flat_map do |lesson|
        lesson.grammar.filter_map do |ref|
          earliest = lessons.find { |other| other.grammar_ref(ref.slug) }
          shown = course.taught_grammar(ref.lesson.slug)
          [lesson.number, ref.slug, shown&.number] unless shown == earliest && shown.number <= lesson.number
        end
      end

      expect(wrong).to(eq([]))
    end

    def earliest_with_character(char)
      lessons.find { |lesson| lesson.vocabulary.any? { |word| word.zh.include?(char) } }&.number
    end
  end

  describe "lookups" do
    let(:data) do
      CourseFixture::DATA.deep_dup.tap do |rows|
        rows["lessons"][1]["vocabulary"] = [
          {"zh" => "杯", "pos" => "m.w.", "tier" => "list"},
          {"zh" => "臺啤", "pos" => "n.", "tier" => "list"}
        ]
        rows["lessons"][2]["vocabulary"] = [
          {"zh" => "杯", "pos" => "n.", "tier" => "list"},
          {"zh" => "你好", "pos" => "phr.", "tier" => "list"}
        ]
        rows["lessons"][2]["grammar"] = [{"slug" => "ma"}, {"slug" => "le"}]
      end
    end

    before { use_course_fixture(data) }

    it "finds the earliest lesson of a word, a grammar point and a character" do
      expect(course.taught_word(["你好"], page: "word", kinds: %w[word]).number).to(eq(1))
      expect(course.taught_grammar("ma").number).to(eq(1))
      expect(course.taught_grammar("le").number).to(eq(3))
      expect(course.taught_character("歡").number).to(eq(1))
      expect(course.taught_character("杯").number).to(eq(2))
    end

    it "follows the part of speech to the page the lesson links to" do
      expect(course.taught_word(["杯"], page: "measure_word", kinds: %w[measure_word character]).number).to(eq(2))
      expect(course.taught_word(["杯"], page: "word", kinds: %w[word measure_word]).number).to(eq(3))
      expect(course.taught_word(["杯"], page: "word", kinds: %w[word]).number).to(eq(2))
      expect(course.taught_word(["杯"], page: "measure_word", kinds: %w[measure_word]).number).to(eq(2))
    end

    it "matches any spelling of the entry" do
      expect(course.taught_word(%w[台啤 臺啤], page: "word", kinds: %w[word]).number).to(eq(2))
      expect(course.taught_word(%w[台啤], page: "word", kinds: %w[word])).to(be_nil)
    end

    it "knows nothing about what the course does not teach" do
      expect(course.taught_word(["電腦"], page: "word", kinds: %w[word])).to(be_nil)
      expect(course.taught_grammar("ba")).to(be_nil)
      expect(course.taught_character("電")).to(be_nil)
    end

    it "is rebuilt with the course data" do
      expect(course.taught_grammar("le").number).to(eq(3))

      use_course_fixture(CourseFixture::DATA)

      expect(course.taught_grammar("le")).to(be_nil)
    end
  end
end
