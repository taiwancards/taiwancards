# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CourseTasks do
  def word(zh, en, zhuyin, tier: "list") = {
    "zh" => zh,
    "pos" => "n.",
    "tier" => tier,
    "en" => en,
    "ru" => en,
    "zhuyin" => zhuyin
  }

  def line(who, zh, en) = {"who" => who, "zh" => zh, "en" => en, "ru" => "ru: #{en}"}

  let(:first) do
    {
      "slug" => "first",
      "number" => 1,
      "text" => {
        "lines" => [
          line("安安", "你好，你是{name}嗎？", "Hi, are you {name}?"),
          line("我", "對，我是學生。", "Yes, I am a student."),
          line("安安", "你喜歡喝咖啡嗎？", "Do you like coffee?"),
          line("我", "我喜歡喝咖啡，也喜歡喝茶。", "I like coffee, and tea too."),
          line("安安", "我們明天一起去買東西吧。", "Let's go shopping tomorrow."),
          line("我", "好啊，明天見。", "Sure, see you tomorrow.")
        ]
      },
      "vocabulary" => [
        word("學生", "student", "ㄒㄩㄝˊ ㄕㄥ"),
        word("喜歡", "to like", "ㄒㄧˇ ㄏㄨㄢ"),
        word("咖啡", "coffee", "ㄎㄚ ㄈㄟ"),
        word("明天", "tomorrow", "ㄇㄧㄥˊ ㄊㄧㄢ"),
        word("東西", "thing", "ㄉㄨㄥ ˙ㄒㄧ"),
        word("一起", "together", "ㄧˋ ㄑㄧˇ"),
        word("茶", "tea", "ㄔㄚˊ", tier: "life"),
        word("喝", "to drink", "ㄏㄜ"),
        word("買", "to buy", "ㄇㄞˇ"),
        word("甚麼", "what", "ㄕㄣˊ ˙ㄇㄜ", tier: "later")
      ],
      "usage" => [
        {"zh" => "不會", "street" => "不會", "standard" => "不客氣", "en" => "thanks"},
        {"zh" => "禮拜", "street" => "禮拜", "standard" => "星期", "en" => "week"},
        {"zh" => "超", "street" => "超", "standard" => "很", "en" => "very"},
        {"zh" => "欸", "street" => "欸", "standard" => "喂", "en" => "hey"},
        {"zh" => "你好", "en" => "greeting"}
      ],
      "tasks" => [
        {"kind" => "cloze", "line" => 1, "gap" => "學生", "wrong" => %w[老師 醫生 朋友], "grammar" => "shi"},
        {"kind" => "reply", "line" => 2, "wrong" => %w[好啊。 不會。 謝謝。]},
        {
          "kind" => "situation",
          "gloss" => {"en" => "Someone thanks you."},
          "right" => "不會！",
          "wrong" => %w[謝謝！ 你好！ 再見！]
        },
        {"kind" => "riddle"}
      ]
    }
  end

  let(:second) do
    {
      "slug" => "second",
      "number" => 2,
      "text" => {
        "lines" => [
          line("安安", "你的手機很漂亮。", "Nice phone."),
          line("我", "謝謝，這是新的。", "Thanks, it's new.")
        ]
      },
      "vocabulary" => [
        word("手機", "mobile phone", "ㄕㄡˇ ㄐㄧ"),
        word("漂亮", "pretty", "ㄆㄧㄠˋ ㄌㄧㄤˋ")
      ],
      "usage" => [],
      "tasks" => []
    }
  end

  let(:extras) do
    {
      "對，我是學生。" => {"odd" => "電腦", "near" => "老師"},
      "我喜歡喝咖啡，也喜歡喝茶。" => {"odd" => "電腦", "near" => "都"},
      "好啊，明天見。" => {"odd" => "電腦", "near" => "今天"},
      "謝謝，這是新的。" => {"odd" => "電腦", "near" => "舊"}
    }
  end

  let(:builder) { described_class.new([second, first], segment: -> (text) { text.chars }, extras:) }

  def tasks_for(lesson, seed = 7) = builder.exercises(lesson, Random.new(seed))

  def right(task) = task["options"][task["answer"]]

  it "turns an authored cloze into a gapped line that keeps its grammar slug" do
    cloze = tasks_for(first).find { |task| task["kind"] == "cloze" }

    expect(cloze["zh"]).to(eq("對，我是＿＿。"))
    expect(right(cloze)).to(eq("學生"))
    expect(cloze["options"]).to(contain_exactly("學生", "老師", "醫生", "朋友"))
    expect(cloze["gloss"]).to(eq("en" => "Yes, I am a student.", "ru" => "ru: Yes, I am a student."))
    expect(cloze["grammar"]).to(eq("shi"))
  end

  it "answers an authored reply with the next line and prompts with the question only" do
    reply = tasks_for(first).find { |task| task["kind"] == "reply" }

    expect(reply["zh"]).to(eq("你喜歡喝咖啡嗎？"))
    expect(right(reply)).to(eq("我喜歡喝咖啡，也喜歡喝茶。"))
    expect(reply["gloss"]["en"]).to(eq("Do you like coffee?"))
  end

  it "turns an authored situation into a prompt with Mandarin options" do
    situation = tasks_for(first).find { |task| task["kind"] == "situation" }

    expect(situation["gloss"]).to(eq("en" => "Someone thanks you."))
    expect(right(situation)).to(eq("不會！"))
    expect(situation).not_to(have_key("zh"))
  end

  it "reports a task of an unknown kind instead of drawing it" do
    tasks_for(first)

    expect(builder.unknown_kinds).to(eq(["first: \"riddle\""]))
  end

  it "fills the lesson up to exactly ten tasks with the generated kinds" do
    kinds = tasks_for(first).map { |task| task["kind"] }

    expect(kinds.size).to(eq(10))
    expect(kinds).to(include("street", "order", "pair", "meaning", "word", "reading"))
  end

  it "never builds a generated task from a line with a placeholder" do
    generated = tasks_for(first).reject { |task| %w[cloze reply situation].include?(task["kind"]) }

    expect(generated.to_json).not_to(include("{name}"))
  end

  it "builds the word order task from a line the learner says" do
    order = tasks_for(first).find { |task| task["kind"] == "order" }

    expect(first.dig("text", "lines").select { |row| row["who"] == "我" }.pluck("en")).to(
      include(order["gloss"]["en"])
    )
    expect(order["order"].sort).to(eq((0...(order["chunks"].size + 2)).to_a))
  end

  describe "a lesson of several blocks" do
    let(:lesson) { CourseFixture::BLOCK_LESSON.merge("number" => 3).except("exercises") }
    let(:blocks) { described_class.new([lesson], segment: -> (text) { text.chars }, extras: {}) }
    let(:tasks) { blocks.exercises(lesson, Random.new(5)) }

    def with_tasks(*authored) = lesson.merge("tasks" => authored)

    it "gaps a line of a notice and records where in the lesson it stands" do
      cloze = tasks.find { |task| task["kind"] == "cloze" }

      expect(cloze["zh"]).to(eq("本週六上午九點到下午三點＿＿。"))
      expect(right(cloze)).to(eq("停水"))
      expect(cloze["gloss"]["en"]).to(eq("No water this Saturday from 9 a.m. to 3 p.m."))
      expect(cloze["target"]).to(eq({"lesson" => "notice-board", "block" => 1, "line" => 1}))
    end

    it "answers a chat message with the next message of the same chat" do
      reply = tasks.find { |task| task["kind"] == "reply" }

      expect([reply["zh"], right(reply)]).to(eq(%w[我今天晚上不回家吃飯。 好，我也不回去。]))
      expect(reply["target"]).to(eq({"lesson" => "notice-board", "block" => 3, "line" => 0}))
    end

    it "reports a gap that is not in the line it names, and a reply to a written line" do
      wrong = %w[甲 乙 丙]
      broken = with_tasks(
        {"kind" => "cloze", "block" => 2, "line" => 0, "gap" => "停水", "wrong" => wrong},
        {"kind" => "reply", "block" => 1, "line" => 1, "wrong" => wrong}
      )
      blocks.exercises(broken, Random.new(5))

      expect(blocks.problems).to(
        eq(
          [
            "notice-board: cloze: 停水 is not in block 2, line 0",
            "notice-board: reply: block 1, line 1 has no spoken answer after it"
          ]
        )
      )
    end

    it "gaps the value of a form field when the gap is in the value" do
      form = with_tasks(
        {"kind" => "cloze", "block" => 4, "line" => 2, "gap" => "內用", "wrong" => %w[外帶 桌號 小碗]}
      )
      cloze = blocks.exercises(form, Random.new(5)).find { |task| task["kind"] == "cloze" }

      expect(cloze["zh"]).to(eq("■＿＿　□外帶"))
    end

    it "draws the generated drills from what is said, not from what is written" do
      said = Huayu::CourseBlocks.lines(lesson["text"]).map { |row| described_class.plain(row["zh"]) }
      order = tasks.find { |task| task["kind"] == "order" }

      expect(said).to(include(order["chunks"].join)) if order
      tasks.select { |task| task["kind"] == "pair" }.each do |pair|
        expect(said).to(include(*pair["pairs"].map { |row| described_class.plain(row["zh"]) }))
      end
    end
  end

  describe "the extra tiles of a word order task" do
    def order_of(tasks) = tasks.find { |task| task["kind"] == "order" }

    it "adds the odd and the near extra authored for the sentence, shuffled in among the chunks" do
      order = order_of(tasks_for(first))
      sentence = extras.keys.find { |text| described_class.plain(text) == order["chunks"].join }

      expect(order["extras"]).to(eq(extras[sentence].values_at("odd", "near")))
      expect(order["order"].sort).to(eq((0...(order["chunks"].size + 2)).to_a))
    end

    it "keeps every other task, and the order of the chunks among themselves, as they were without extras" do
      bare = described_class.new([second, first], segment: -> (text) { text.chars }, extras: {})
      with = tasks_for(first, 11)
      without = bare.exercises(first, Random.new(11))
      size = order_of(with)["chunks"].size

      expect(with.reject { |task| task["kind"] == "order" }).to(eq(without.reject { |task| task["kind"] == "order" }))
      expect(order_of(with)["order"].select { |slot| slot < size }).to(eq(order_of(without)["order"]))
      expect(order_of(with).except("extras", "order")).to(eq(order_of(without).except("order")))
    end

    it "records a sentence that has no authored extras so the build can stop on it" do
      bare = described_class.new([second, first], segment: -> (text) { text.chars }, extras: {})
      order = order_of(bare.exercises(first, Random.new(7)))

      expect(bare.missing_extras).to(eq([order["chunks"].join]))
      expect(order).not_to(have_key("extras"))
      expect(builder.tap { |own| own.exercises(first, Random.new(7)) }.missing_extras).to(be_empty)
    end

    def order_lesson(lines, number: 9)
      first.merge(
        "number" => number,
        "slug" => "order-#{number}",
        "text" => {"lines" => lines.map { |zh| line("我", zh, "Prompt for #{zh}") }},
        "tasks" => []
      )
    end

    def chars_and(*words) = -> (text) { text.scan(Regexp.union(*words, /./)) }

    it "never fuses words to fit, and takes another line of the lesson instead of one that is too long" do
      long = "好，聽妳的。我們今天一起去夜市買東西吃吧！"
      short = "我們一起去夜市吧。"
      lesson = order_lesson([long, short])
      words = chars_and("我們", "今天", "一起", "夜市", "東西")
      tasks = described_class.new(
        [lesson],
        segment: words,
        extras: {short => {"odd" => "電腦", "near" => "都"}},
        names: []
      )
      order = order_of(tasks.exercises(lesson, Random.new(3)))

      expect(order["chunks"]).to(eq(%w[我們 一起 去 夜市 吧]))
      expect(tasks.unplaced_orders).to(be_empty)
    end

    it "keeps a cast name, a number, a date and a clock time whole" do
      text = "王老師，十二月二十號九點半，一百二十五個。"
      lesson = order_lesson([text])
      tasks = described_class.new([lesson], segment: -> (clause) { clause.chars }, extras: {}, names: ["王老師"])

      expect(order_of(tasks.exercises(lesson, Random.new(3)))["chunks"]).to(
        eq(%w[王老師 十二月 二十號 九點半 一百二十五 個])
      )
    end

    it "keeps a form of a cast member's name as one tile where the segmenter would cut across it" do
      lesson = order_lesson(["豪哥的臉色好白。"])
      across = -> (clause) { clause.scan(/哥的|\p{Han}/) }
      tasks = described_class.new([lesson], segment: across, extras: {}, names: [], forms: ["豪哥"])

      expect(order_of(tasks.exercises(lesson, Random.new(3)))["chunks"]).to(eq(%w[豪哥 的 臉 色 好 白]))
    end

    it "keeps the Latin letters of a name form in its tile although the segmenter drops them" do
      lesson = order_lesson(["Amy姐，中午吃什麼？"])
      han = -> (clause) { clause.scan(/\p{Han}/) }
      tasks = described_class.new([lesson], segment: han, extras: {}, names: [], forms: ["Amy姐"])

      expect(order_of(tasks.exercises(lesson, Random.new(3)))["chunks"]).to(eq(%w[Amy姐 中 午 吃 什 麼]))
    end

    it "takes the forms of every cast member's name from the cast file" do
      expect(described_class.names).to(
        include("林詩安", "詩安", "林冠宇", "吳家豪", "家豪", "豪哥", "阿翰", "Amy姐", "阿豪")
      )
    end

    it "allows three tiles only in the first five lessons" do
      text = "我是大學生。"
      early = order_lesson([text], number: 5)
      later = order_lesson([text], number: 6)
      words = chars_and("大學生")

      expect(
        order_of(described_class.new([early], segment: words, extras: {}, names: []).exercises(early, Random.new(3)))
      )
        .to(
          be_present
        )
      expect(
        order_of(described_class.new([later], segment: words, extras: {}, names: []).exercises(later, Random.new(3)))
      )
        .to(
          be_nil
        )
    end

    it "follows an authored cut of a clause instead of the analyzer" do
      text = "新聞說明天不用上班。"
      lesson = order_lesson([text])
      tasks = described_class.new(
        [lesson],
        segment: chars_and("新聞", "說明", "不用", "上班"),
        extras: {},
        names: [],
        cuts: {"新聞說明天不用上班" => %w[新聞 說 明天 不用 上班]}
      )

      expect(order_of(tasks.exercises(lesson, Random.new(3)))["chunks"]).to(eq(%w[新聞 說 明天 不用 上班]))
    end

    it "takes a line of nine tiles only when no line of the lesson has four to eight" do
      nine = "我們今天一起去夜市買東西吧。"
      lesson = order_lesson([nine])
      tasks = described_class.new(
        [lesson],
        segment: chars_and("我們", "今天", "一起", "夜市"),
        extras: {},
        names: []
      )

      expect(order_of(tasks.exercises(lesson, Random.new(3)))["chunks"].size).to(eq(9))
      expect(tasks.unplaced_orders).to(be_empty)
    end

    it "lists a lesson with no fitting line and leaves every other task as it was" do
      lesson = order_lesson(["我們今天一起去夜市吧。"])
      fitting = described_class.new(
        [lesson],
        segment: chars_and("我們", "今天", "一起", "夜市"),
        extras: {},
        names: []
      )
      unfit = described_class.new([lesson], segment: -> (clause) { clause.chars }, extras: {}, names: [])
      with = fitting.exercises(lesson, Random.new(3))
      without = unfit.exercises(lesson, Random.new(3))

      expect(order_of(with)["chunks"]).to(eq(%w[我們 今天 一起 去 夜市 吧]))
      expect(order_of(without)).to(be_nil)
      expect(unfit.unplaced_orders).to(eq(["9 order-9"]))
      expect(without.size).to(eq(with.size))
      expect(with.reject { |task| task["kind"] == "order" } - without).to(be_empty)
    end

    it "gives the order task of a level test its extras too" do
      exam = builder.exam({"order" => 1}, [first, second])

      expect(exam.select { |task| task["kind"] == "order" }).to(all(satisfy { |task| task["extras"].size == 2 }))
      expect(builder.missing_extras).to(be_empty)
    end
  end

  it "asks for the spoken form of a usage pair and gives no translation away" do
    street = tasks_for(first).find { |task| task["kind"] == "street" }

    expect(street["zh"]).to(eq(first["usage"].find { |entry| entry["street"] == right(street) }["standard"]))
    expect(street["options"]).to(all(satisfy { |option| %w[不會 禮拜 超 欸].include?(option) }))
    expect(street).not_to(have_key("gloss"))
  end

  it "draws distractors from this and earlier lessons only, and never asks for a word left for later" do
    later_words = second["vocabulary"].pluck("zh")
    tasks = tasks_for(first)

    options = tasks.flat_map { |task| Array(task["options"]) }.map { |option|
      option.is_a?(Hash) ? option["en"] : option
    }
    expect(options & (later_words + ["mobile phone", "pretty"])).to(be_empty)
    expect(tasks.filter_map { |task| task["zh"] }).not_to(include("甚麼"))
  end

  it "generates a cloze and a reply when a lesson has no authored tasks yet" do
    plain = first.merge("tasks" => [], "number" => 3, "slug" => "third")
    builder = described_class.new([first, second, plain], segment: -> (text) { text.chars })

    kinds = builder.exercises(plain, Random.new(3)).map { |task| task["kind"] }

    expect(kinds).to(include("cloze", "reply"))
    expect(kinds.size).to(eq(10))
  end

  it "gives the same tasks for the same input" do
    expect(tasks_for(first, 11)).to(
      eq(
        described_class
          .new([first, second], segment: -> (text) { text.chars }, extras:)
          .exercises(first, Random.new(11))
      )
    )
  end

  it "draws a level test of twenty tasks from the lessons of a stage" do
    exam = builder.exam({"order" => 1}, [first, second])

    expect(exam.size).to(be <= 20)
    expect(exam.map { |task| task["kind"] }).not_to(include("street"))
  end

  describe "a review lesson with little vocabulary of its own" do
    let(:glyphs) { %w[山 水 火 木 金 土 日 月 風 雨 雲 花 草 魚 鳥 馬 牛 羊 米 竹] }

    def lesson(number, stage, words: [], lines: [])
      {
        "slug" => "lesson-#{number}",
        "number" => number,
        "stage" => stage,
        "text" => {"lines" => lines},
        "vocabulary" => words,
        "usage" => [],
        "tasks" => []
      }
    end

    def stage_lessons(count, tiers)
      (1..count).map do |number|
        words = tiers.each_with_index.map do |tier, offset|
          zh = glyphs[(number - 1) * tiers.size + offset]
          word("#{zh}子", "#{tier} #{number}", "ㄅㄚ ㄗ˙", tier:)
        end

        lesson(number, "a1", words:)
      end
    end

    def subjects(tasks)
      tasks.filter_map do |task|
        case task["kind"]
        when "meaning"
          task["zh"]
        when "word", "reading"
          task["options"][task["answer"]]
        end
      end
    end

    it "is topped up to ten with words of earlier lessons of its stage, the level's words first, none twice" do
      earlier = stage_lessons(6, %w[list life])
      other = lesson(7, "novice2", words: [word("別的", "elsewhere", "ㄅㄧㄝˊ ˙ㄉㄜ")])
      review = lesson(8, "a1", lines: [line("我", "我們今天複習一下。", "Let's review today.")])
      builder = described_class.new([other, review, *earlier], segment: -> (text) { text.chars })

      tasks = builder.exercises(review, Random.new(5))
      picked = subjects(tasks)
      tiers = earlier.flat_map { |row| row["vocabulary"] }.to_h { |entry| [entry["zh"], entry["tier"]] }

      expect(tasks.size).to(eq(described_class::TARGET))
      expect(picked.size).to(eq(picked.uniq.size))
      expect(picked).to(all(satisfy { |zh| tiers.key?(zh) }))
      expect(picked.count { |zh| tiers[zh] == "list" }).to(eq(6))
      expect(tasks.uniq.size).to(eq(tasks.size))
      expect(builder.exercises(review, Random.new(5))).to(eq(tasks))
    end

    it "spreads the review over the stage instead of taking the nearest lessons" do
      earlier = stage_lessons(10, %w[list])
      review = lesson(11, "a1", lines: [line("我", "我們今天複習一下。", "Let's review today.")])
      builder = described_class.new([review, *earlier], segment: -> (text) { text.chars })

      picked = subjects(builder.exercises(review, Random.new(5)))

      expect(picked.size).to(eq(9))
      expect(picked).to(include("山子"))
      expect(picked).not_to(include("#{glyphs[9]}子"))
    end
  end
end
