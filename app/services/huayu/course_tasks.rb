# frozen_string_literal: true

module Huayu
  class CourseTasks
    LANGS = Locales::STORED
    KINDS = %w[meaning word reading cloze reply situation street order pair].freeze
    RANK = KINDS.each_with_index.to_h.freeze
    WORD_KINDS = %w[meaning word reading].freeze
    TARGET = 10
    EXAM_SIZE = 20
    EXAM_MIX = {
      "meaning" => 5,
      "word" => 3,
      "reading" => 3,
      "cloze" => 3,
      "reply" => 2,
      "situation" => 2,
      "order" => 1,
      "pair" => 1
    }.freeze
    BLANK = "＿＿"
    PUNCTUATION = /[？！。，、「」…：]/
    CLAUSE_BREAK = /[\p{P}\p{So}]/
    NUMERALS = "零〇一二三四五六七八九十百千萬兩"
    TIME_UNIT = /[#{NUMERALS}]+(?:月|號|日|點半|點鐘|點|分鐘|分)/
    NUMBER = /[#{NUMERALS}]{2,}/
    LEARNER = "我"
    ORDER_LENGTH = (5..26)
    ORDER_CHUNKS = (3..8)
    ORDER_TILES = (4..8)
    SHORT_ORDER_TILES = (3..8)
    SHORT_ORDER_LESSONS = 5
    LONG_ORDER_TILES = 9
    PAIR_LENGTH = (4..18)
    PAIRS = 4
    WRONG = 3
    REPLY_REACH = 8
    CLOZES = 2
    REVIEW_TIERS = %w[list life].freeze
    EXTRAS = JsonData.new("huayu/course_order_extras.json")
    EXTRA_ROLES = %w[odd near].freeze

    SAME_WORD = -> (a, b) { a["zh"] == b["zh"] }
    SAME_GLOSS = -> (a, b) { a["zh"] == b["zh"] || a["en"] == b["en"] }
    SAME_STREET = -> (a, b) { a["street"] == b["street"] }
    GLOSS_BREAK = /[,;，；、]/

    attr_reader :problems, :unknown_kinds, :missing_extras, :unplaced_orders

    def self.plain(sentence) = sentence.to_s.gsub(CLAUSE_BREAK, "").gsub(/[[:space:]]/, "")

    def self.names = CourseCast.speakers.keys | CourseCast.forms | CourseLessons::DATA.value.fetch("speakers", {}).keys

    def initialize(
      lessons,
      segment:,
      extras: EXTRAS.value,
      names: self.class.names,
      forms: CourseCast.forms,
      cuts: CourseSegmentation.cuts
    )
      @lessons = lessons.sort_by { |lesson| lesson["number"] }
      @segment = segment
      @cuts = cuts
      @forms = Regexp.union(forms.sort_by { |form| -form.length }) if forms.any?
      @extras = extras.transform_keys { |sentence| self.class.plain(sentence) }
      @units = Regexp.union(*names.compact_blank.sort_by { |name| -name.length }, TIME_UNIT, NUMBER)
      @problems = []
      @unknown_kinds = []
      @missing_extras = []
      @unplaced_orders = []
      @words = @lessons.flat_map { |lesson| words_of(lesson) }.select { |word| word["en"].present? }
      @replies = @lessons.flat_map { |lesson| replies_of(lesson) }
      @streets = @lessons.flat_map do |lesson|
        Array(lesson["usage"]).select { |entry| pair?(entry) }.map { |entry|
          entry.merge("lesson" => lesson["number"])
        }
      end
    end

    def exercises(lesson, rng, street: true) = drawn(lesson, rng, street:).map { |task| with_extras(task) }

    def exam(stage, lessons)
      order = stage["order"].to_i
      rng = Random.new((order * 104_729) + 7)
      pool = lessons.flat_map { |lesson| drawn(lesson, Random.new((lesson["number"] * 31) + order), street: false) }

      by_kind = pool.group_by { |task| task["kind"] }
      picked = EXAM_MIX.flat_map { |kind, count| Array(by_kind[kind]).shuffle(random: rng).first(count) }
      picked += (pool - picked).shuffle(random: rng).first(EXAM_SIZE - picked.size) if picked.size < EXAM_SIZE
      picked.shuffle(random: rng).map { |task| with_extras(task) }
    end

    def personal?(row) = ([row["zh"]] + row.values_at(*LANGS)).any? { |text| CoursePersona.slots?(text) }

    private

    def drawn(lesson, rng, street:)
      authored = Array(lesson["tasks"]).filter_map { |task| authored(lesson, task, rng) }
      authored = sentence_tasks(lesson, rng) if Array(lesson["tasks"]).empty?
      tasks = authored + generated(lesson, rng, TARGET - authored.size, street:)
      tasks += review_tasks(lesson, rng, TARGET - tasks.size, tasks)
      placed = tasks.filter_map { |task| task["kind"] == "order" ? order_for(lesson, task["line"], tasks) : task }
      tasks = placed + top_up(lesson, placed, tasks.size - placed.size)
      tasks.each_with_index.sort_by { |task, index| [RANK.fetch(task["kind"], KINDS.size), index] }.map(&:first)
    end

    def authored(lesson, task, rng)
      blocks = CourseBlocks.blocks(lesson["text"])
      target = CourseBlocks.target(task, lesson: lesson["slug"])
      line = CourseBlocks.part(blocks, target)
      wrong = Array(task["wrong"])
      case task["kind"]
      when "cloze"
        gap = task["gap"].to_s
        text = CourseBlocks.texts(line.to_h).find { |candidate| gap.present? && candidate.include?(gap) }
        return problem(lesson, "cloze: #{gap} is not in #{address(task)}") unless text

        authored_choice(
          lesson,
          rng,
          "cloze",
          gap,
          wrong,
          "zh" => CourseBlocks.gapped(text, gap),
          "gloss" => gloss(line),
          "grammar" => task["grammar"].presence,
          "target" => target.address
        )
      when "reply"
        answer = target && CourseBlocks.part(blocks, target.with(line: target.line + 1))
        unless line && answer && CourseBlocks.speech?(blocks[target.block])
          return problem(lesson, "reply: #{address(task)} has no spoken answer after it")
        end

        authored_choice(
          lesson,
          rng,
          "reply",
          answer["zh"],
          wrong,
          "zh" => line["zh"],
          "gloss" => gloss(line),
          "target" => target.address
        )
      when "situation"
        prompt = task["gloss"].to_h.slice(*LANGS).compact_blank
        return problem(lesson, "situation: no prompt") if prompt.empty? || task["right"].blank?

        authored_choice(lesson, rng, "situation", task["right"], wrong, "gloss" => prompt)
      else
        @unknown_kinds << "#{lesson["slug"]}: #{task["kind"].inspect}"
        nil
      end
    end

    def authored_choice(lesson, rng, kind, right, wrong, extra)
      options = [right, *wrong]
      unless wrong.size == WRONG && options.uniq.size == options.size && options.all?(&:present?)
        return problem(lesson, "#{kind}: needs #{WRONG} distinct wrong options besides #{right}")
      end

      choice(rng, kind, right, wrong, extra)
    end

    def address(task) = task.slice("block", "line").map { |key, value| "#{key} #{value.inspect}" }.join(", ")

    def problem(lesson, text)
      @problems << "#{lesson["slug"]}: #{text}"
      nil
    end

    def sentence_tasks(lesson, rng) = [*cloze_tasks(lesson, rng), reply_task(lesson, rng)].compact

    def generated(lesson, rng, room, street:)
      return [] unless room.positive?

      once = [(street_task(lesson, rng) if street), order_task(lesson, rng), pair_task(lesson, rng)].compact.first(room)
      once + word_tasks(lesson, rng, room - once.size)
    end

    def top_up(lesson, tasks, room)
      return [] unless room.positive?

      rng = Random.new(Zlib.crc32("#{lesson["slug"]} top up"))
      words = word_tasks(lesson, rng, room, tasks.filter_map { |task| subject_of(task) })
      words + review_tasks(lesson, rng, room - words.size, tasks + words)
    end

    def word_tasks(lesson, rng, room, used = [])
      used = used.dup
      tasks = []
      WORD_KINDS.cycle do |kind|
        break if tasks.size >= room

        task = word_task(kind, lesson, rng, used)
        if task
          tasks << task
        elsif WORD_KINDS.none? { |other| fresh(lesson, other, used).any? }
          break
        end
      end

      tasks
    end

    def word_task(kind, lesson, rng, used)
      candidates = fresh(lesson, kind, used)
      return nil if candidates.empty?

      word = candidates[rng.rand(candidates.size)]
      used << word["zh"]
      build_word_task(kind, word, lesson, rng)
    end

    def build_word_task(kind, word, lesson, rng)
      return nil if kind == "reading" && word["zhuyin"].blank?

      pool = pool_for(lesson).reject { |other| confusable?(kind, other, word) }
      case kind
      when "meaning"
        others = pick(rng, pool, word, SAME_GLOSS)
        wrong = others.map { |other| gloss(other) }
        others.size == WRONG ? choice(rng, kind, gloss(word), wrong, "zh" => word["zh"]) : nil
      when "word"
        others = pick(rng, pool, word, SAME_WORD)
        others.size == WRONG ? choice(rng, kind, word["zh"], others.pluck("zh"), "gloss" => gloss(word)) : nil
      else
        others = pick(rng, pool, word, SAME_WORD)
        others.size == WRONG ? choice(rng, kind, word["zh"], others.pluck("zh"), "zh" => word["zhuyin"]) : nil
      end
    end

    def confusable?(kind, other, word)
      mine = word["zh"].to_s
      theirs = other["zh"].to_s
      return true if theirs.include?(mine) || mine.include?(theirs)
      return true if LANGS.any? { |lang| senses(other[lang]).intersect?(senses(word[lang])) }

      kind == "reading" && other["zhuyin"].present? && other["zhuyin"].split == word["zhuyin"].to_s.split
    end

    def senses(text) = text.to_s.split(GLOSS_BREAK).map { |part| part.strip.downcase }.reject(&:empty?)

    def review_tasks(lesson, rng, room, tasks)
      return [] unless room.positive?

      taken = tasks.filter_map { |task| subject_of(task) }
      kinds = WORD_KINDS.cycle
      review_words(lesson, rng).each_with_object([]) do |word, reviews|
        break reviews if reviews.size >= room
        next if taken.include?(word["zh"])

        task = WORD_KINDS.size.times.lazy.filter_map { build_word_task(kinds.next, word, lesson, rng) }.first
        reviews << task if task
      end
    end

    def subject_of(task)
      case task["kind"]
      when "meaning"
        task["zh"]
      when "word", "reading"
        task["options"][task["answer"]]
      end
    end

    def review_words(lesson, rng)
      earlier = @lessons.select { |other| other["stage"] == lesson["stage"] && other["number"] < lesson["number"] }
      spread = spread_order(earlier)
      REVIEW_TIERS
        .flat_map { |tier|
          columns = spread.map do |other|
            words_of(other).select { |word| word["tier"] == tier && word["en"].present? }.shuffle(random: rng)
          end

          interleave(columns)
        }
        .uniq { |word| word["zh"] }
    end

    def spread_order(rows)
      return rows if rows.size < 3

      picked = []
      (rows.size * 4).times do |step|
        index = (bit_reversed(step) * rows.size).floor
        picked << index unless picked.include?(index)
      end

      (picked + (0...rows.size).to_a).uniq.map { |index| rows[index] }
    end

    def bit_reversed(step)
      value = 0.0
      scale = 0.5
      while step.positive?
        value += scale if step.odd?
        step >>= 1
        scale /= 2
      end

      value
    end

    def interleave(columns)
      depth = columns.map(&:size).max.to_i
      (0...depth).flat_map { |row| columns.filter_map { |column| column[row] } }
    end

    def fresh(lesson, kind, used)
      words = words_of(lesson).reject { |word|
        used.include?(word["zh"]) || word["tier"] == "later" || word["en"].blank?
      }
      return words unless kind == "reading"

      readable = words.select { |word| word["zhuyin"].present? }
      longer = readable.select { |word| word["zh"].length >= 2 }
      longer.presence || readable
    end

    def cloze_tasks(lesson, rng)
      vocab = words_of(lesson).select { |word| word["zh"].length >= 2 }
      tasks = []
      taken = []
      plain_lines(lesson).each do |line|
        break if tasks.size >= CLOZES

        word = vocab.find { |entry| line["zh"].scan(entry["zh"]).size == 1 && taken.exclude?(entry["zh"]) }
        others = word ? pick(rng, pool_for(lesson), word, SAME_WORD) : []
        next if others.size < WRONG

        taken << word["zh"]
        tasks <<
          choice(
            rng,
            "cloze",
            word["zh"],
            others.pluck("zh"),
            "zh" => line["zh"].sub(word["zh"], BLANK),
            "gloss" => gloss(line)
          )
      end

      tasks
    end

    def reply_task(lesson, rng)
      turns = turns_of(lesson)
      return nil if turns.empty?

      ask, answer = turns[rng.rand(turns.size)]
      earlier = @replies.select { |reply| reply["lesson"] < lesson["number"] }
      close = earlier.select { |reply| lesson["number"] - reply["lesson"] <= REPLY_REACH }
      earlier = close if close.size >= WRONG
      correct = {"zh" => answer["zh"], "lesson" => lesson["number"]}
      others = pick(rng, earlier, correct, SAME_WORD)
      return nil if others.size < WRONG

      choice(rng, "reply", answer["zh"], others.pluck("zh"), "zh" => ask["zh"], "gloss" => gloss(ask))
    end

    def order_task(lesson, rng)
      fitting = plain_lines(lesson).select { |line| ORDER_LENGTH.cover?(line["zh"].gsub(PUNCTUATION, "").length) }
      own = fitting.select { |line| line["who"] == LEARNER }
      candidates = own.presence || fitting
      return nil if candidates.empty?

      source = candidates[rng.rand(candidates.size)]
      clauses = clauses_of(source["zh"])
      slots = clauses.sum(&:size).clamp(..ORDER_CHUNKS.max).clamp(clauses.size..)
      return nil unless ORDER_CHUNKS.cover?(slots)

      shuffled(rng, slots)
      {"kind" => "order", "line" => source}
    end

    def order_for(lesson, drawn, tasks)
      lines = plain_lines(lesson).select { |line| line["en"].present? }.map { |line| [line, tiles_of(line["zh"])] }
      fitting = lines.select { |_line, tiles| tile_range(lesson).cover?(tiles.size) }
      fitting = lines.select { |_line, tiles| tiles.size == LONG_ORDER_TILES } if fitting.empty?

      kept = fitting.find { |line, _tiles| line == drawn }
      line, tiles = kept ||
        preferred(fitting, used_lines(tasks), Random.new(Zlib.crc32("#{lesson["slug"]} #{drawn["zh"]}")))
      unless line
        @unplaced_orders << "#{lesson["number"]} #{lesson["slug"]}"
        return nil
      end

      {
        "kind" => "order",
        "gloss" => gloss(line),
        "chunks" => tiles,
        "order" => shuffled(Random.new(Zlib.crc32(tiles.join)), tiles.size),
        "answer" => 0
      }
    end

    def tile_range(lesson) = lesson["number"].to_i <= SHORT_ORDER_LESSONS ? SHORT_ORDER_TILES : ORDER_TILES

    def preferred(fitting, used, rng)
      return nil if fitting.empty?

      best = fitting
        .group_by { |line, _tiles|
          [used.include?(line["zh"]) ? 1 : 0, Array(line["grammar"]).empty? ? 1 : 0, line["who"] == LEARNER ? 0 : 1]
        }
        .min_by(&:first)
        .last
      best[rng.rand(best.size)]
    end

    def used_lines(tasks)
      tasks
        .flat_map { |task|
          case task["kind"]
          when "cloze"
            [task["zh"].to_s.sub(BLANK, task["options"][task["answer"]].to_s)]
          when "reply"
            [task["zh"], task["options"][task["answer"]]]
          when "pair"
            Array(task["pairs"]).pluck("zh")
          else
            []
          end
        }
        .to_set
    end

    def clauses_of(text)
      text.split(CLAUSE_BREAK).filter_map { |clause|
        @segment.call(clause).compact_blank.presence
      }
    end

    def tiles_of(text)
      text.split(CLAUSE_BREAK).flat_map { |clause|
        whole_units(clause.gsub(/[[:space:]]/, ""), @cuts[clause] || segmented(clause))
      }
    end

    def segmented(clause)
      return @segment.call(clause).compact_blank unless @forms

      clause
        .split(/(#{@forms})/)
        .flat_map { |piece| piece.match?(/\A(?:#{@forms})\z/) ? [piece] : @segment.call(piece) }
        .compact_blank
    end

    def whole_units(clause, tokens)
      return tokens unless tokens.join == clause

      bounds = tokens.each_with_object([0]) { |token, edges| edges << (edges.last + token.length) }
      spans = clause.to_enum(:scan, @units).map { [Regexp.last_match.begin(0), Regexp.last_match.end(0)] }
      spans = spans.select { |from, to| bounds.include?(from) && bounds.include?(to) }
      tokens.each_with_index.with_object([]) do |(token, index), tiles|
        span = spans.find { |from, to| bounds[index] >= from && bounds[index + 1] <= to }
        if span && bounds[index] > span.first
          tiles[-1] += token
        else
          tiles << token
        end
      end
    end

    def with_extras(task)
      return task unless task["kind"] == "order"

      sentence = task["chunks"].join
      extras = @extras.fetch(sentence, {}).values_at(*EXTRA_ROLES).compact_blank
      if extras.empty?
        @missing_extras << sentence
        return task
      end

      placing = Random.new(Zlib.crc32(sentence))
      order = task["order"].dup
      extras.each_index { |offset| order.insert(placing.rand(order.size + 1), task["chunks"].size + offset) }
      task.merge("extras" => extras, "order" => order)
    end

    def pair_task(lesson, rng)
      lines = plain_lines(lesson).select { |line| PAIR_LENGTH.cover?(line["zh"].length) && line["en"].present? }
      source = if lines.size >= PAIRS
        lines
      else
        words_of(lesson).select { |word|
          word["en"].present? && word["tier"] != "later"
        }
      end
      return nil if source.size < PAIRS

      pairs = source.shuffle(random: rng).first(PAIRS).map { |row| row.slice("zh", *LANGS) }
      {"kind" => "pair", "pairs" => pairs, "order" => shuffled(rng, PAIRS), "answer" => 0}
    end

    def street_task(lesson, rng)
      own = Array(lesson["usage"]).select { |entry| pair?(entry) }
      return nil if own.empty?

      entry = own[rng.rand(own.size)]
      others = @streets.select { |row| row["lesson"] <= lesson["number"] && row["street"] != entry["street"] }
      distractors = pick(rng, others, entry.merge("lesson" => lesson["number"]), SAME_STREET)
      return nil if distractors.size < WRONG

      choice(rng, "street", entry["street"], distractors.pluck("street"), "zh" => entry["standard"])
    end

    def pair?(entry) = entry["street"].present? && entry["standard"].present?

    def words_of(lesson)
      Array(lesson["vocabulary"]).map do |word|
        SpokenTones.yi_bu(word["zh"], word).merge("lesson" => lesson["number"])
      end
    end

    def pool_for(lesson) = @words.select { |word| word["lesson"] <= lesson["number"] }

    def plain_lines(lesson) = CourseBlocks.lines(lesson["text"]).reject { |line| personal?(line) }

    def turns_of(lesson)
      speech = CourseBlocks.blocks(lesson["text"]).select { |block| CourseBlocks.speech?(block) }
      speech.flat_map { |block| CourseBlocks.parts(block).each_cons(2).to_a }.select do |ask, answer|
        ask["who"].present? &&
          answer["who"].present? &&
          ask["who"] != answer["who"] &&
          !personal?(ask) &&
          !personal?(answer)
      end
    end

    def replies_of(lesson)
      turns_of(lesson).map { |_ask, answer| {"zh" => answer["zh"], "lesson" => lesson["number"]} }
    end

    def gloss(row) = row.slice(*LANGS)

    def near(rng, candidates, correct, distinct)
      candidates
        .reject { |candidate| distinct.call(candidate, correct) }
        .map { |candidate| [score(candidate, correct) + rng.rand(4), candidate] }
        .sort_by { |score, candidate| [-score, candidate["zh"].to_s] }
        .map(&:last)
    end

    def score(candidate, correct)
      score = 0
      score += 3 if candidate["pos"] && candidate["pos"] == correct["pos"]
      score += 4 if candidate["zh"].to_s.chars.intersect?(correct["zh"].to_s.chars)
      score += 2 if candidate["lesson"] == correct["lesson"]
      gap = (candidate["lesson"].to_i - correct["lesson"].to_i).abs
      score += 4 if gap <= 3
      score += 2 if gap.between?(4, 8)
      score -= 4 if gap > 15
      score += 3 if candidate["zhuyin"].to_s.split.size == correct["zhuyin"].to_s.split.size
      score
    end

    def pick(rng, candidates, correct, distinct)
      near(rng, candidates, correct, distinct).each_with_object([]) do |candidate, chosen|
        break chosen if chosen.size == WRONG

        chosen << candidate if chosen.none? { |taken| distinct.call(candidate, taken) }
      end
    end

    def shuffled(rng, size)
      order = (0...size).to_a
      loop do
        order = order.shuffle(random: rng)
        break unless size > 1 && order.each_with_index.all? { |value, index| value == index }
      end

      order
    end

    def choice(rng, kind, right, wrong, extra = {})
      options = [right, *wrong]
      order = shuffled(rng, options.size)
      {"kind" => kind, "options" => options.values_at(*order), "answer" => order.index(0)}.merge(extra).compact
    end
  end
end
