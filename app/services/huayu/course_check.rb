# frozen_string_literal: true

module Huayu
  class CourseCheck
    LANGS = Locales::STORED
    STYLES = {
      "notice" => %w[document steps minutes],
      "sign" => %w[door board truck station chart],
      "form" => %w[card order_sheet bill slip certificate application report_card invitation screen questionnaire]
    }.freeze
    CHOICES = {
      "announcement" => {"source" => %w[news phone_alert weather public_address invigilator]},
      "text" => {
        "genre" => %w[diary article letter email web_page label postcard list slide card leaflet menu]
      }
    }.freeze
    CHATS = %w[direct group].freeze
    REQUIRED = {
      "dialogue" => "lines",
      "message" => "items",
      "sign" => "lines",
      "announcement" => "lines",
      "notice" => "items",
      "text" => "paragraphs"
    }.freeze
    FORM_ROLES = %w[field row].freeze
    CAPTIONS = %w[about place].freeze
    SIDES = %w[me other].freeze
    LINK_TYPES = %w[culture everyday phrases notices metro calendar medicine].freeze
    BARE_LINKS = %w[metro calendar medicine].freeze
    EVERYDAY = AppData.path("huayu/taiwan_everyday.json")

    def initialize(data = CourseLessons::DATA.value)
      @data = data
      @lessons = Array(data["lessons"]).sort_by { |lesson| lesson["number"].to_i }
      @culture = Array(data["culture"]).to_set { |note| note["slug"] }
      @problems = []
    end

    def call
      @lessons.each_with_index { |lesson, index| check_lesson(lesson, @lessons.first(index)) }
      @problems
    end

    private

    def check_lesson(lesson, earlier)
      @slug = lesson["slug"]
      text = lesson["text"].to_h
      blocks = CourseBlocks.blocks(text)
      problem("text has no blocks") if blocks.empty?
      blocks.each_with_index { |block, index| check_block(block, index) }
      check_say(lesson["say"], blocks)
      Array(lesson["tasks"]).each { |task| check_task(task, blocks) }
      Array(lesson["links"]).each { |link| check_link(link) }
      check_recycle(lesson, blocks, earlier)
      Array(lesson["checks"]).each_with_index { |check, at| check_check(check, "check #{at}") }
      check_retelling(lesson["retelling"]) if lesson.key?("retelling")
      check_drills(lesson)
    end

    def check_check(check, spot)
      return problem("#{spot}: not an object") unless check.is_a?(Hash)

      problem("#{spot}: no Mandarin") if check["zh"].blank?
      problem("#{spot}: answer must be true or false") unless [true, false].include?(check["answer"])
      check_translated(check, spot)
    end

    def check_retelling(retelling)
      return problem("retelling: not an object") unless retelling.is_a?(Hash)

      lines = Array(retelling["lines"])
      answers = []
      lines.each_with_index do |line, at|
        spot = "retelling line #{at}"
        next problem("#{spot}: not an object") unless line.is_a?(Hash)

        Textbook::Cloze.problems(line["zh"]).each { |found| problem("#{spot}: #{found}") }
        answers.concat(Textbook::Cloze.answers(line["zh"]))
        check_translated(line, spot)
      end

      problem("retelling: no gap") if answers.empty?
      missing = multiset(answers).filter_map { |word, count| word if count > multiset(Array(retelling["bank"]))[word] }
      problem("retelling: the bank lacks #{missing.join(", ")}") if missing.any?
    end

    def check_drills(lesson)
      problem("drills must sit on a grammar ref of the lesson") if lesson.key?("drills")
      Array(lesson["grammar"]).each do |ref|
        drills = Array(ref["drills"])
        next if drills.empty?
        if GrammarLessons.find(ref["slug"]).nil?
          next problem("drills on #{ref["slug"].inspect}: no such grammar lesson")
        end

        drills.each_with_index { |drill, at| check_drill(drill, "drill #{ref["slug"]} #{at}") }
      end
    end

    def check_drill(drill, spot)
      return problem("#{spot}: not an object") unless drill.is_a?(Hash)

      case drill["kind"]
      when "cloze"
        check_cloze_drill(drill, spot)
      when "order"
        check_order_drill(drill, spot)
      else
        return problem("#{spot}: kind #{drill["kind"].inspect} is not cloze or order")
      end

      check_translated(drill, spot)
    end

    def check_cloze_drill(drill, spot)
      Textbook::Cloze.problems(drill["zh"]).each { |found| problem("#{spot}: #{found}") }
      answers = Textbook::Cloze.answers(drill["zh"])
      problem("#{spot}: needs exactly one gap") unless answers.size == 1
      wrong = Array(drill["wrong"])
      unless wrong.size == 3 && wrong.uniq.size == 3 && wrong.all?(String) && wrong.none?(&:blank?)
        problem("#{spot}: needs three distinct wrong options")
      end

      problem("#{spot}: a wrong option is the answer") if answers.any? { |answer| wrong.include?(answer) }
    end

    def check_order_drill(drill, spot)
      chunks = Array(drill["chunks"])
      problem("#{spot}: needs at least three chunks") if chunks.size < 3
      Array(drill["accept"]).each_with_index do |accepted, at|
        unless multiset(Array(accepted)) == multiset(chunks)
          problem("#{spot}: accept #{at} is not a reordering of the chunks")
        end
      end

      clash = Array(drill["extras"]) & chunks
      problem("#{spot}: extra #{clash.join(", ")} is also a chunk") if clash.any?
    end

    def multiset(items) = items.tally.tap { |counts| counts.default = 0 }

    def check_block(block, index)
      where = "block #{index}"
      kind = block["kind"].to_s
      return problem("#{where}: unknown kind #{kind.inspect}") unless CourseBlocks::KINDS.include?(kind)

      problem("#{where}: #{block["ref"].inspect} is no #{kind} of /notices") if block["ref"].present?
      check_choice(block["register"], CourseBlocks::REGISTERS, "#{where} register") if block.key?("register")
      check_choice(block["style"], STYLES.fetch(kind, []), "#{where} style") if block.key?("style")
      check_choice(block["chat"], CHATS, "#{where} chat") if kind == "message" && block.key?("chat")
      CHOICES.fetch(kind, {}).each { |key, allowed| check_choice(block[key], allowed, "#{where} #{key}") }
      check_parts(block, where)
      CAPTIONS.each { |key| check_translated(block[key], "#{where} #{key}") if block.key?(key) }
      Array(block["glosses"]).each_with_index do |gloss, at|
        problem("#{where} gloss #{at}: no Mandarin") if gloss["zh"].blank?
        check_translated(gloss, "#{where} gloss #{at}")
      end
    end

    def check_parts(block, where)
      key = REQUIRED[block["kind"]]
      parts = CourseBlocks.parts(block)
      if key && Array.wrap(block[key]).empty?
        problem("#{where}: no #{key}")
      elsif block["kind"] == "form" && parts.none? { |part| part["role"].in?(FORM_ROLES) }
        problem("#{where}: a form needs fields or rows")
      end

      parts.each_with_index do |part, at|
        spot = "#{where} line #{at}"
        problem("#{spot}: no Mandarin") if part["zh"].blank?
        problem("#{spot}: no speaker") if CourseBlocks.speech?(block) && part["who"].blank?
        check_choice(part["side"], SIDES, "#{spot} side") if part.key?("side")
        check_translated(part, spot)
        check_row(part, spot) if part["role"] == "row"
      end
    end

    def check_row(part, spot)
      options = Array(part["options"])
      ticked = part["ticked"]
      problem("#{spot}: options must be Mandarin strings") unless options.all?(String)
      return if ticked.nil? || ticked == true || ticked == false || ticked.is_a?(Integer)

      problem("#{spot}: ticks #{ticked.inspect}, not one of its options") unless (Array(ticked) - options).empty?
    end

    def check_translated(row, spot)
      missing = LANGS.reject { |lang| row.is_a?(Hash) && row[lang].present? }
      problem("#{spot}: no #{missing.join(", ")}") if missing.any?
    end

    def check_choice(value, allowed, spot)
      problem("#{spot}: #{value.inspect} is not one of #{allowed.join(", ")}") unless allowed.include?(value)
    end

    def check_say(say, blocks)
      return if say.nil?

      problem("say points at nothing") if CourseBlocks.part(blocks, CourseBlocks.target(say)).nil?
    end

    def check_task(task, blocks)
      return unless %w[cloze reply].include?(task["kind"])

      spot = "#{task["kind"]} #{task.slice("block", "line").to_json}"
      return problem("#{spot}: names no block in a lesson of #{blocks.size}") if blocks.size > 1 && !task.key?("block")

      target = CourseBlocks.target(task)
      part = CourseBlocks.part(blocks, target)
      return problem("#{spot}: points at nothing") if part.nil?

      if task["kind"] == "cloze"
        gap = task["gap"].to_s
        unless CourseBlocks.texts(part).any? { |text| text.include?(gap) }
          problem("#{spot}: #{gap.inspect} is not in it")
        end
      elsif !CourseBlocks.speech?(blocks[target.block]) ||
          CourseBlocks.part(blocks, target.with(line: target.line + 1)).nil?
        problem("#{spot}: no spoken answer follows it")
      end
    end

    def check_link(link)
      type = link["type"].to_s
      ref = link["ref"].presence
      spot = "link #{type}:#{ref}"
      return problem("#{spot}: unknown type") unless LINK_TYPES.include?(type)
      return (problem("#{spot}: takes no ref") if ref) if BARE_LINKS.include?(type)
      return problem("#{spot}: no ref") if ref.nil?

      problem("#{spot}: not found") unless link_found?(type, ref)
    end

    def link_found?(type, ref)
      case type
      when "culture"
        @culture.include?(ref)
      when "everyday"
        area, tag = ref.split("/", 2)
        tag ? everyday.include?([area, tag]) : TaiwanEverydayImporter::DOMAINS.include?(area)
      when "phrases"
        TaiwanPhrases.scene(ref).present?
      when "notices"
        TaiwanNotices.find(ref).present? || TaiwanNotices.situations.include?(ref)
      end
    end

    def everyday
      @everyday ||= JSON
        .parse(EVERYDAY.read)
        .flat_map { |entry|
          [
            [entry["domain"].presence || "life", entry["tag"]],
            *Array(entry["also"]).map { |row| row.values_at("domain", "tag") }
          ]
        }
        .reject { |pair| pair.last.blank? }
        .to_set
    end

    def check_recycle(lesson, blocks, earlier)
      words = Array(lesson["recycle"])
      return if words.empty?

      own = blocks
        .flat_map { |block| CourseBlocks.parts(block) }
        .flat_map { |part| CourseBlocks.texts(part) }
        .join("\n")
      before = earlier
        .flat_map { |row|
          Array(row["vocabulary"]).map { |word| word["zh"] } +
            CourseBlocks.all_parts(row["text"]).flat_map { |part|
              CourseBlocks.texts(part)
            }
        }
        .join("\n")
      words.each do |word|
        next problem("recycle #{word.inspect}: not a word") unless word.is_a?(String) && word.present?

        problem("recycle #{word}: not in this lesson") unless own.include?(word)
        problem("recycle #{word}: not in an earlier lesson") unless before.include?(word)
      end
    end

    def problem(text) = @problems << "#{@slug}: #{text}"
  end
end
