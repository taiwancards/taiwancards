# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CourseLessons do
  describe "the course data" do
    before { described_class.reset! }

    let(:tasks) { described_class.lessons.flat_map(&:exercises) + described_class.stages.flat_map(&:exam) }

    it "runs through five stages, from Novice 1 to B1" do
      expect(described_class.stages.map(&:slug)).to(eq(%w[novice1 novice2 a1 a2 b1]))
      expect(described_class.stages.map(&:band)).to(all(start_with("TOCFL")))
    end

    it "gives every stage a grammar level, a placement grade and a TOCFL word list" do
      slugs = described_class.stages.map(&:slug)

      expect(slugs.map { |slug| Huayu::GrammarLessons.level_for(slug) }).to(eq((1..slugs.size).to_a))
      expect(Placement::ItemBank::STAGES).to(eq(slugs.to_h { |slug| [slug, Huayu::GrammarLessons.level_for(slug)] }))
      expect(Huayu::CourseProgress::BANDS.keys).to(eq(slugs))
    end

    it "numbers the lessons from one with no gaps, each in a stage that exists" do
      known = described_class.stages.map(&:slug).to_set

      expect(described_class.lessons.map(&:number)).to(eq((1..described_class.lessons.size).to_a))
      expect(described_class.lessons.map(&:stage).uniq).to(all(satisfy { |slug| known.include?(slug) }))
    end

    it "estimates a lesson at fifty seconds a task, rounded up to five minutes" do
      expect(described_class.lessons.map(&:minutes)).to(
        all(be_between(5, 60).and(satisfy { |minutes| (minutes % 5).zero? }))
      )
      lesson = described_class.lessons.first
      expect(lesson.minutes).to(eq((lesson.task_count * 50 / 300.0).ceil * 5))
    end

    it "counts every lesson by the tasks of its exercises tab" do
      described_class.lessons.each do |lesson|
        expect(lesson.counted_keys).to(eq([*lesson.retelling, *lesson.exercises].map(&:key).uniq), lesson.slug)
        expect(lesson.counted_keys).to(be_present, lesson.slug)
      end
    end

    it "points every grammar reference at a real grammar lesson" do
      missing = described_class.lessons.flat_map { |lesson| lesson.grammar.reject(&:lesson).map(&:slug) }

      expect(missing).to(be_empty)
    end

    it "passes the check of every block, task target, link and recycled word" do
      expect(Huayu::CourseCheck.new.call).to(eq([]))
    end

    it "tags a line only with grammar its own lesson teaches" do
      strays = described_class.lessons.flat_map do |lesson|
        lesson.parts.flat_map(&:grammar).reject { |slug| lesson.grammar_ref(slug) }.map { |slug|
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
        lesson.texts + lesson.vocabulary.reject(&:form_of).map(&:zh) + [lesson.zh_title]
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

  describe "a lesson of blocks" do
    before { use_course_fixture(CourseFixture::BLOCK_DATA) }

    let(:lesson) { described_class.find("notice-board") }

    it "reads every block with its kind, register and Mandarin parts" do
      expect(lesson.blocks.map { |block| [block.kind, block.register] }).to(
        eq(
          [
            %w[dialogue spoken],
            %w[notice official],
            %w[sign written],
            %w[message spoken],
            %w[form official],
            %w[announcement official],
            %w[text written],
            %w[form official]
          ]
        )
      )
      expect(lesson.blocks[1].detail("heading")).to(eq("公告"))
      expect(lesson.blocks[1].caption("about", :ru)).to(eq("Висит у лифта."))
      expect(lesson.blocks[1].glosses.map { |gloss| [gloss.zh, gloss.translated(:en)] }).to(eq([%w[住戶 residents]]))
      expect(lesson.blocks[4].parts_of("row").map { |row| row.detail("ticked") }).to(eq([%w[小], 2, false]))
      expect(lesson).not_to(be_dialogue)
    end

    it "keeps the spoken lines apart from every part, and lists every text once" do
      expect(lesson.lines.map(&:zh)).to(
        eq(
          %w[
            你看樓下的公告了嗎？
            看了，星期六停水。
            我今天晚上不回家吃飯。
            好，我也不回去。
          ]
        )
      )
      expect(lesson.parts.size).to(be > lesson.lines.size)
      expect(lesson.texts).to(include("停水通知", "桌號", "5", "■內用　□外帶", "統一發票", "{name}"))
      expect(lesson.texts).to(eq(lesson.texts.uniq))
    end

    it "finds the key line, a task's target and the lines before it through one address" do
      cloze, reply = lesson.exercises

      expect(lesson.key_line.zh).to(eq("看了，星期六停水。"))
      expect(lesson.target_of(cloze)).to(eq(Huayu::CourseBlocks::Target.new(block: 1, line: 1, lesson: "notice-board")))
      expect(lesson.part_at(lesson.target_of(cloze)).zh).to(eq("本週六上午九點到下午三點停水。"))
      expect(lesson.target_of(reply)).to(eq(Huayu::CourseBlocks::Target.new(block: 3, line: 0, lesson: "notice-board")))
      expect(lesson.context(lesson.target_of(reply), 3).map(&:zh)).to(eq(["我今天晚上不回家吃飯。"]))
    end

    it "finds the target of an exercise built before targets were stored" do
      cloze = lesson.exercises.first.with(target: nil)

      expect(lesson.target_of(cloze)).to(eq(Huayu::CourseBlocks::Target.new(block: 1, line: 1, lesson: "notice-board")))
    end

    it "reads the links and counts a linked culture note as a note of the lesson" do
      expect(lesson.links.map { |link| [link.type, link.ref] }).to(include(%w[everyday food/麵食], ["metro", nil]))
      expect(lesson.recycle).to(eq(%w[我]))
      expect(described_class.lessons_with_note(described_class.culture_note("line-app")).map(&:slug)).to(
        eq(%w[hello where-from notice-board])
      )
    end

    it "gaps a line where the gap stands, in its text or in its value" do
      field = lesson.blocks[4].parts_of("field").last

      expect(field.gapped("內用").value).to(eq("■＿＿　□外帶"))
      expect(field.gapped("用餐").zh).to(eq("＿＿方式"))
      expect(field.gapped("沒有")).to(eq(field))
    end
  end

  describe "the check of the course data" do
    def problems(lesson) = Huayu::CourseCheck.new(CourseFixture::DATA.merge("lessons" => [lesson])).call

    let(:lesson) { CourseFixture::BLOCK_LESSON.deep_dup.merge("recycle" => []) }

    it "finds nothing wrong in a lesson that uses every block kind" do
      expect(problems(lesson)).to(eq([]))
    end

    it "asks for six translations of every Mandarin part, caption and gloss" do
      lesson["text"]["blocks"][1]["items"][0].delete("ja")
      lesson["text"]["blocks"][2]["place"].delete("de")
      lesson["text"]["blocks"][1]["glosses"][0].delete("vi")

      expect(problems(lesson)).to(
        eq(
          [
            "notice-board: block 1 line 1: no ja",
            "notice-board: block 1 gloss 0: no vi",
            "notice-board: block 2 place: no de"
          ]
        )
      )
    end

    it "checks the kind, the choices and the required lines of a block" do
      blocks = lesson["text"]["blocks"]
      blocks[2]["style"] = "neon"
      blocks[5]["source"] = "radio"
      blocks[6]["paragraphs"] = []
      blocks[4]["rows"][0]["ticked"] = %w[中]
      blocks << {"kind" => "poster"} << {"kind" => "form", "ref" => "garbage"}

      expect(problems(lesson)).to(
        eq(
          [
            "notice-board: block 2 style: \"neon\" is not one of door, board, truck, station, chart",
            "notice-board: block 4 line 3: ticks [\"中\"], not one of its options",
            "notice-board: block 5 source: \"radio\" is not one of news, phone_alert, weather, public_address, invigilator",
            "notice-board: block 6: no paragraphs",
            "notice-board: block 8: unknown kind \"poster\"",
            "notice-board: block 9: \"garbage\" is no form of /notices",
            "notice-board: block 9: a form needs fields or rows"
          ]
        )
      )
    end

    it "checks that every task points at a line that holds it" do
      lesson["tasks"] = [
        {"kind" => "cloze", "line" => 0, "gap" => "你"},
        {"kind" => "cloze", "block" => 2, "line" => 0, "gap" => "停水"},
        {"kind" => "cloze", "block" => 1, "line" => 7, "gap" => "停水"},
        {"kind" => "reply", "block" => 1, "line" => 1},
        {"kind" => "reply", "block" => 3, "line" => 1}
      ]
      lesson["say"] = {"block" => 7, "line" => 99}

      expect(problems(lesson)).to(
        eq(
          [
            "notice-board: say points at nothing",
            "notice-board: cloze {\"line\":0}: names no block in a lesson of 8",
            "notice-board: cloze {\"block\":2,\"line\":0}: \"停水\" is not in it",
            "notice-board: cloze {\"block\":1,\"line\":7}: points at nothing",
            "notice-board: reply {\"block\":1,\"line\":1}: no spoken answer follows it",
            "notice-board: reply {\"block\":3,\"line\":1}: no spoken answer follows it"
          ]
        )
      )
    end

    it "checks every link against the sections it points into, and every recycled word" do
      lesson["links"] = [
        {"type" => "culture", "ref" => "no-such-note"},
        {"type" => "everyday", "ref" => "food/上網"},
        {"type" => "everyday", "ref" => "life/上網"},
        {"type" => "everyday", "ref" => "drinks"},
        {"type" => "phrases", "ref" => "opera"},
        {"type" => "notices", "ref" => "shops"},
        {"type" => "notices", "ref" => "drink_sticker"},
        {"type" => "metro", "ref" => "red"},
        {"type" => "tv"}
      ]
      lesson["recycle"] = %w[停水 火車]

      expect(problems(lesson)).to(
        eq(
          [
            "notice-board: link culture:no-such-note: not found",
            "notice-board: link everyday:food/上網: not found",
            "notice-board: link phrases:opera: not found",
            "notice-board: link notices:drink_sticker: not found",
            "notice-board: link metro:red: takes no ref",
            "notice-board: link tv:: unknown type",
            "notice-board: recycle 停水: not in an earlier lesson",
            "notice-board: recycle 火車: not in this lesson",
            "notice-board: recycle 火車: not in an earlier lesson"
          ]
        )
      )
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
