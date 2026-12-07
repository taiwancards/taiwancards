# frozen_string_literal: true

require "rails_helper"

RSpec.describe "The tiles of the course's word order tasks" do
  before { Huayu::CourseLessons.reset! }

  let(:variants) {
    %w[你妳 他她它牠 臺台 裡裏 姐姊 什甚 畫劃 闆板 分份 錶表 了瞭 濕溼 嚐嘗 念唸 週周]
      .map(&:chars)
  }
  let(:lessons) { Huayu::CourseLessons.lessons }
  let(:authored) { Huayu::CourseTasks::EXTRAS.value }

  let(:orders) do
    own = lessons.flat_map { |lesson|
      lesson.exercises.select { |task| task.kind == "order" }.map { |task| [lesson, task] }
    }
    exams = Huayu::CourseLessons.stages.flat_map do |stage|
      stage.exam.select { |task| task.kind == "order" }.map { |task| [source_of(task, stage), task] }
    end

    own + exams
  end

  let(:met) do
    lessons.each_with_object({}) do |lesson, first|
      lesson.vocabulary.reject { |word| word.tier == "later" }.each { |word| first[word.zh] ||= lesson.number }
    end
  end

  let(:forms) do
    links = lessons.flat_map(&:vocabulary).select(&:form_of).map { |word| [word.zh, word.form_of] }
    links.each_with_object(Hash.new { |hash, key| hash[key] = Set[key] }) do |(form, base), groups|
      joined = groups[form] | groups[base]
      joined.each { |member| groups[member] = joined }
    end
  end

  let(:glosses) do
    lessons.flat_map(&:vocabulary).group_by(&:zh).transform_values { |words| words.map(&:en).compact.to_set }
  end

  def source_of(task, stage)
    sentence = task.chunks.join
    lessons.select { |lesson| lesson.stage == stage.slug }.find do |lesson|
      lesson.lines.any? { |line| Huayu::CourseTasks.plain(line.zh) == sentence }
    end
  end

  def variant?(word, chunk)
    return false if word == chunk
    return true if forms[word].include?(chunk)
    return false if word.length != chunk.length

    word.chars.zip(chunk.chars).all? { |a, b|
      a == b || variants.any? { |group| group.include?(a) && group.include?(b) }
    }
  end

  let(:words) do
    common = JSON.parse(Huayu::CommonWordsImporter::PATH.read).pluck("text")
    lessons.flat_map(&:vocabulary).map(&:zh).to_set |
      Huayu::SegmentationVocabulary.words.to_set |
      common.to_set |
      Huayu::CourseSegmentation.cuts.values.flatten.to_set
  end

  let(:units) do
    names = Huayu::CourseTasks.names.compact_blank.sort_by { |name| -name.length }
    /\A#{Regexp.union(*names, Huayu::CourseTasks::TIME_UNIT, Huayu::CourseTasks::NUMBER)}\z/
  end

  def line_of(lesson, task) = lesson.lines.find { |row| Huayu::CourseTasks.plain(row.zh) == task.chunks.join }

  it "has a word order task to show at all" do
    expect(orders.size).to(be >= 135)
    expect(orders.map(&:first)).to(all(be_present))
  end

  it "takes four to eight tiles, three only in the first five lessons, nine only where no line is shorter" do
    long = [131, 180, 217]
    off = orders.filter_map do |lesson, task|
      range = if lesson.number <= Huayu::CourseTasks::SHORT_ORDER_LESSONS
        Huayu::CourseTasks::SHORT_ORDER_TILES
      else
        Huayu::CourseTasks::ORDER_TILES
      end

      fits = range.cover?(task.chunks.size) ||
        (long.include?(lesson.number) && task.chunks.size == Huayu::CourseTasks::LONG_ORDER_TILES)
      "#{lesson.number} #{task.chunks.join("|")}" unless fits
    end

    expect(off).to(be_empty)
  end

  it "never builds a word order task from a line with a persona placeholder" do
    personal = orders.select do |lesson, task|
      line = line_of(lesson, task)
      [line.zh, *task.gloss.values].any? { |text| Huayu::CoursePersona.slots?(text) }
    end

    expect(personal.map { |lesson, task| "#{lesson.number} #{task.chunks.join}" }).to(be_empty)
  end

  it "cuts tiles only where the lesson's words end, keeping names, numbers and dates whole" do
    fused = orders.flat_map do |lesson, task|
      task
        .chunks
        .reject { |tile|
          tile.length == 1 ||
            tile.match?(units) ||
            tile.match?(/\A[A-Za-z0-9]+\z/) ||
            words.include?(tile) ||
            Huayu::WordFrequency.known?(tile)
        }
        .map { |tile| "#{lesson.number} #{task.chunks.join("|")}: #{tile}" }
    end

    expect(fused).to(be_empty)
  end

  it "gives every word order task exactly two extras, an odd one and a near one, from the authored file" do
    short = orders.reject { |_lesson, task| task.extras.size == 2 }.map { |_lesson, task| task.chunks.join }
    keys = authored.keys.map { |sentence| Huayu::CourseTasks.plain(sentence) }

    expect(short).to(be_empty)
    expect(orders.map { |_lesson, task| task.chunks.join }).to(all(satisfy { |sentence| keys.include?(sentence) }))
    expect(authored.values.map(&:keys)).to(all(eq(%w[odd near])))
  end

  it "only uses words the learner has met by that lesson" do
    unmet = orders.flat_map do |lesson, task|
      task.extras.reject { |word| met[word] && met[word] <= lesson.number }.map { |word| "#{lesson.number}: #{word}" }
    end

    expect(unmet).to(be_empty)
  end

  it "never offers a chunk of the sentence, the same word twice, a variant spelling or a synonym of a chunk" do
    offenders = orders.flat_map do |lesson, task|
      problems = []
      problems << "the two extras are the same" if task.extras.uniq.size != task.extras.size
      task.extras.each do |word|
        problems << "#{word} is a chunk" if task.chunks.include?(word)
        task.chunks.each do |chunk|
          problems << "#{word} is a variant of #{chunk}" if variant?(word, chunk)
          problems << "#{word} means the same as #{chunk}" if glosses[word]&.intersect?(glosses.fetch(chunk, Set.new))
        end
      end

      problems.map { |problem| "#{lesson.number} #{task.chunks.join}: #{problem}" }
    end

    expect(offenders).to(be_empty)
  end

  it "never lets a chunk run across a punctuation mark of its sentence" do
    crossing = orders.filter_map do |lesson, task|
      line = line_of(lesson, task)
      clauses = line.zh.split(/[\p{P}\p{So}]/).map { |clause| clause.gsub(/[[:space:]]/, "") }.reject(&:empty?)
      breaks = clauses.each_with_object([]) { |clause, ends| ends << ends.last.to_i + clause.length }
      ends = task.chunks.each_with_object([]) { |chunk, stops| stops << stops.last.to_i + chunk.length }
      "#{lesson.number} #{line.zh}: #{task.chunks.join(" | ")}" unless (breaks - ends).empty?
    end

    expect(crossing).to(be_empty)
  end

  it "keeps no authored extras for a sentence that is no longer a word order task" do
    used = orders.map { |_lesson, task| task.chunks.join }.to_set

    expect(authored.keys.reject { |sentence| used.include?(Huayu::CourseTasks.plain(sentence)) }).to(be_empty)
  end
end
