# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::WenyanLessons do
  let(:lessons) { described_class.lessons }

  it "gives every word a meaning, a reading for each character and a named source" do
    lessons.each do |lesson|
      lesson.words.each_value do |word|
        spot = "#{lesson.slug} #{word.id}"

        expect(word.gloss).to(be_present, spot)
        expect(word.zhuyin.split.size).to(eq(word.text.length), spot)
        expect(word.pinyin.split.size).to(eq(word.text.length), spot)
        expect(described_class::SOURCES.keys).to(include(word.from), spot) if word.definition
      end
    end
  end

  it "says everything in every language" do
    raw = JSON.parse(Rails.root.join("data/huayu/wenyan_lessons.json").read)
    told = -> (node) {
      case node
      when Hash
        node.key?("ru") ? [node] : node.values.flat_map(&told)
      when Array
        node.flat_map(&told)
      else
        []
      end
    }
    rows = told.call(raw)

    expect(rows.size).to(be > 7_000)
    expect(rows.reject { |row| Locales::STORED.all? { |key| row[key].present? } }).to(be_empty)
    expect(rows.select { |row| row.except("ru").values.grep(/\p{Cyrillic}/).any? }).to(be_empty)
  end

  it "explains every word of a text and nothing else" do
    lessons.each do |lesson|
      expect(lesson.lines.flat_map(&:words).map(&:id).uniq).to(match_array(lesson.words.keys), lesson.slug)
    end
  end

  it "leads every modern word of a bridge to words of the same phrase and says what each one does" do
    lessons.each do |lesson|
      bridges = lesson.lines.flat_map(&:bridges) + lesson.rules.map(&:bridge)
      bridges.each do |bridge|
        spot = "#{lesson.slug} #{bridge.old.map(&:text).join}"

        expect((bridge.old + bridge.new).map(&:role) - described_class::ROLES).to(be_empty, spot)
        expect(bridge.new.flat_map { |token| token.from.to_a }).to(all(be_between(0, bridge.old.size - 1)), spot)
        expect(bridge.new.any?(&:from)).to(be(true), spot)
      end
      lesson.lines.each do |line|
        expect(line.bridges.flat_map(&:old).filter_map(&:id)).to(eq(line.words.map(&:id)), lesson.slug)
      end
    end
  end

  it "keeps each task solvable from its own data" do
    lessons.each do |lesson|
      lesson.tasks.each do |task|
        case task.kind
        when "choice"
          expect(task.options.uniq.size).to(eq(4), task.question)
          expect(task.answer).to(be_between(0, 3), task.question)
        when "order"
          expect(task.order.sort).to(eq((0...task.chunks.size).to_a), task.question)
        when "pair"
          expect(task.pairs.map(&:last).uniq.size).to(eq(task.pairs.size), task.question)
          expect(task.order.sort).to(eq((0...task.pairs.size).to_a), task.question)
        end
      end
    end
  end

  it "names every text of the present lists with its schools and every earlier one once" do
    eras = described_class.eras
    now = eras.flat_map(&:texts).pluck("zh")
    earlier = eras.flat_map(&:earlier).pluck("zh")

    schools = eras.flat_map(&:texts).flat_map { |text| text["schools"] }.tally

    expect([now.size, earlier.size]).to(eq([26, 25]))
    expect((now + earlier).uniq.size).to(eq(51))
    expect(schools).to(eq("general" => 15, "vocational" => 14, "comprehensive" => 6))
  end

  it "finds the lesson about an idiom but not about its everyday words" do
    lesson = described_class.find("shou-zhu-dai-tu")

    expect(lesson).to(be_about("守株待兔"))
    expect(lesson).not_to(be_about("者"))
  end

  it "stays apart from the dictionary, the frequencies and the study decks" do
    readers = Rails.root.glob("{app,lib,config,db}/**/*.{rb,rake,slim,js}").select { |file|
      file.read.match?(/WenyanLessons|wenyan_lessons/)
    }
    names = readers.map { |file| file.relative_path_from(Rails.root).to_s }.grep_v(%r{\Aapp/views/wenyan/})

    expect(names).to(
      match_array(
        %w[
          app/controllers/wenyan_controller.rb
          app/helpers/nav_helper.rb
          app/helpers/wenyan_helper.rb
          app/services/admin/page_labels.rb
          app/services/huayu/connections.rb
          app/services/huayu/old_chinese_lessons.rb
          app/services/huayu/source_audit.rb
          app/services/huayu/wenyan_lessons.rb
          app/services/site/sitemap.rb
        ]
      )
    )
  end
end
