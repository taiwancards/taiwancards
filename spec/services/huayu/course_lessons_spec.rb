# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CourseLessons do
  describe "the course data" do
    before { described_class.reset! }

    let(:tasks) { described_class.lessons.flat_map(&:exercises) + described_class.stages.flat_map(&:exam) }

    it "runs through four stages, from Novice 1 to A2" do
      expect(described_class.stages.map(&:slug)).to(eq(%w[novice1 novice2 a1 a2]))
      expect(described_class.stages.map(&:band)).to(all(start_with("TOCFL")))
    end

    it "numbers the lessons from one with no gaps, each in a stage that exists" do
      known = described_class.stages.map(&:slug).to_set

      expect(described_class.lessons.map(&:number)).to(eq((1..described_class.lessons.size).to_a))
      expect(described_class.lessons.map(&:stage).uniq).to(all(satisfy { |slug| known.include?(slug) }))
    end

    it "points every grammar reference at a real grammar lesson" do
      missing = described_class.lessons.flat_map { |lesson| lesson.grammar.reject(&:lesson).map(&:slug) }

      expect(missing).to(be_empty)
    end

    it "tags a line only with grammar its own lesson teaches" do
      strays = described_class.lessons.flat_map do |lesson|
        lesson.lines.flat_map(&:grammar).reject { |slug| lesson.grammar_ref(slug) }.map { |slug|
          "#{lesson.slug}: #{slug}"
        }
      end

      expect(strays).to(eq([]))
    end

    it "knows every speaker of every line" do
      unknown = described_class.lessons.flat_map(&:lines).map(&:who).uniq.reject { |who| described_class.speaker(who) }

      expect(unknown).to(eq([]))
      expect(described_class.speaker("我")).to(be_learner)
    end

    it "links every lesson that has a culture note to a note of the pool" do
      raw = described_class::DATA.value["lessons"].select { |row| row["culture"].present? }

      expect(raw.map { |row| described_class.find(row["slug"]).culture_note&.slug }).to(eq(raw.pluck("culture")))
    end

    it "writes Taiwan with 臺 in its own Chinese, keeping 台 only for a word taught as a variant" do
      chinese = described_class.lessons.flat_map do |lesson|
        lesson.lines.map(&:zh) + lesson.vocabulary.reject(&:form_of).map(&:zh) + [lesson.zh_title]
      end

      expect(chinese.grep(/台灣/)).to(be_empty)
    end

    it "gives every task a well formed answer of a kind the page can draw" do
      tasks.each do |task|
        expect(%w[meaning word reading cloze reply situation street order pair]).to(include(task.kind))
        case task.kind
        when "order"
          expect(task.order.sort).to(eq((0...task.tiles.size).to_a))
        when "pair"
          expect(task.order.sort).to(eq((0...task.pairs.size).to_a))
        else
          expect(task.options.size).to(eq(4))
          expect(task.options.uniq.size).to(eq(4))
          expect(task.answer).to(be_between(0, 3))
        end
      end
    end

    it "gives every lesson ten exercises" do
      expect(described_class.lessons.reject { |lesson| lesson.exercises.size == 10 }.map(&:number)).to(be_empty)
    end

    it "builds a level test for every stage" do
      expect(described_class.stages.map { |stage| stage.exam.size }).to(all(eq(20)))
    end
  end

  describe "the loader" do
    before { use_course_fixture }

    let(:lesson) { described_class.find("hello") }

    it "reads the situation, the key line and the localized speakers" do
      expect(lesson.situation_for(:ru)).to(eq("Первый вечер в квартире."))
      expect(lesson.key_line.zh).to(eq("我要喝茶，謝謝。"))
      expect(described_class.speaker("安安").label(:ru)).to(eq("Ан-ан"))
      expect(described_class.speaker("安安").label(:vi)).to(eq("An-an"))
      expect(described_class.speaker("我")).to(be_learner)
    end

    it "gives a title without placeholders for plain text, and the Mandarin title when nothing else is there" do
      expect(lesson.heading(:en)).to(eq("Hello, Xiaohua"))
      expect(described_class.find("scooters").heading(:ja)).to(eq("Scooters"))
    end

    it "reads usage notes with and without a pair" do
      plain, pair = lesson.usage

      expect([plain.zh, plain.pair?]).to(eq(["你好", false]))
      expect([pair.street, pair.standard, pair.pair?]).to(eq(%w[不會 不客氣] + [true]))
    end

    it "sorts the words into tiers and leaves the later ones out of a deck" do
      expect(lesson.tiers.map(&:first)).to(eq(%w[list life later]))
      expect(lesson.vocabulary.select(&:for_deck?).map(&:zh)).to(eq(%w[你好 歡迎]))
      expect(lesson.vocabulary.last.form_of).to(eq("什麼"))
    end

    it "finds the line that carries a grammar point" do
      expect(lesson.carrier("ma").zh).to(eq("你好！你是{name}嗎？"))
      expect(lesson.carrier("le")).to(be_nil)
    end

    it "keeps culture notes in a pool that lessons link to" do
      note = described_class.culture_note("line-app")

      expect(described_class.culture_notes.map(&:slug)).to(eq(%w[line-app night-markets]))
      expect(lesson.culture_note).to(eq(note))
      expect(described_class.find("scooters").culture_note).to(be_nil)
      expect(described_class.lessons_with_note(note).map(&:slug)).to(eq(%w[hello where-from]))
      expect(described_class.lessons_with_note(described_class.culture_note("night-markets"))).to(eq([]))
    end

    it "keeps the grammar slug of an authored cloze" do
      expect(lesson.exercises.map(&:grammar)).to(eq([nil, "ma"]))
    end

    it "knows the slugs its progress is stored under" do
      expect(described_class.completion_slugs).to(eq(%w[hello where-from scooters exam:novice1 exam:novice2]))
    end
  end

  describe ".lexemes_for" do
    it "links a measure word to its measure-word entry and anything else to the word or the character" do
      month = create(:lexeme, kind: :character, text: "月")
      create(:lexeme, kind: :measure_word, text: "月")
      sheet = create(:lexeme, kind: :measure_word, text: "張")
      create(:lexeme, kind: :character, text: "張")
      word = create(:lexeme, kind: :word, text: "書")
      create(:lexeme, kind: :measure_word, text: "書")

      found = described_class.lexemes_for([%w[月 n.], %w[張 m.w.], %w[書 n.]])

      expect(found).to(eq({["月", false] => month, ["張", true] => sheet, ["書", false] => word}))
    end
  end
end
