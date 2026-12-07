# frozen_string_literal: true

require "rails_helper"

RSpec.describe Huayu::CourseBlocks do
  let(:lines) { [{"who" => "安安", "zh" => "你好！"}, {"who" => "我", "zh" => "你好。"}] }
  let(:blocks) { described_class.blocks(CourseFixture::BLOCK_LESSON["text"]) }

  describe ".blocks" do
    it "reads the old dialogue text as one dialogue block" do
      expect(described_class.blocks({"kind" => "dialogue", "lines" => lines})).to(
        eq([{"kind" => "dialogue", "lines" => lines}])
      )
      expect(described_class.blocks(nil)).to(eq([{"kind" => "dialogue", "lines" => []}]))
    end

    it "keeps authored blocks in their order" do
      expect(blocks.map { |block| block["kind"] }).to(eq(%w[dialogue notice sign message form announcement text form]))
    end

    it "fills a block that names a notice from /notices, keeping what the lesson sets itself" do
      invoice = blocks.last

      expect(invoice).not_to(have_key("ref"))
      expect(invoice.values_at("kind", "style", "heading")).to(eq(%w[form slip 電子發票證明聯]))
      expect(invoice["title"]).to(include("zh" => "統一發票", "en" => be_present))
      expect(invoice["fields"].first).to(
        include("label" => "年期別", "value" => "115年09-10月", "ru" => be_present)
      )
    end

    it "leaves a reference it cannot fill for the check to report" do
      kept = described_class.blocks({"blocks" => [{"kind" => "notice", "ref" => "invoice"}]}).first

      expect(kept).to(eq({"kind" => "notice", "ref" => "invoice"}))
    end
  end

  describe ".parts" do
    it "lists every Mandarin part of a block in reading order, with its role" do
      notice = described_class.parts(blocks[1])

      expect(notice.map { |part| [part["role"], part["zh"]] }).to(
        eq(
          [
            %w[title 停水通知],
            %w[item 本週六上午九點到下午三點停水。],
            %w[item 請住戶先準備用水。],
            %w[closing 造成不便，敬請見諒。],
            %w[issuer 管理委員會]
          ]
        )
      )
    end

    it "reads a form field's label as its Mandarin and keeps the value beside it" do
      field = described_class.parts(blocks[4]).find { |part| part["role"] == "field" }

      expect(field.values_at("zh", "value")).to(eq(%w[桌號 5]))
      expect(described_class.texts(field)).to(eq(%w[桌號 5]))
      expect(described_class.parts(blocks[4]).map { |part| part["role"] }.uniq).to(eq(%w[title field row handwriting]))
    end

    it "gives the spoken lines of dialogues and chats, not the written parts" do
      text = CourseFixture::BLOCK_LESSON["text"]

      expect(described_class.lines(text).pluck("zh")).to(
        eq(
          %w[
            你看樓下的公告了嗎？
            看了，星期六停水。
            我今天晚上不回家吃飯。
            好，我也不回去。
          ]
        )
      )
      expect(described_class.all_parts(text).size).to(be > 20)
    end
  end

  describe ".target" do
    it "reads an old line index as a line of the first block" do
      expect(described_class.target(2)).to(eq(described_class::Target.new(block: 0, line: 2)))
      expect(described_class.target({"line" => 4})).to(eq(described_class::Target.new(block: 0, line: 4)))
    end

    it "reads a block and a line, and keeps the lesson an exercise was built from" do
      target = described_class.target({"block" => 1, "line" => 2}, lesson: "notice-board")

      expect([target.block, target.line, target.lesson]).to(eq([1, 2, "notice-board"]))
      expect(target.address).to(eq({"lesson" => "notice-board", "block" => 1, "line" => 2}))
    end

    it "refuses an address that is not a pair of indexes" do
      [nil, -1, {"line" => "2"}, {"block" => -1, "line" => 0}, {"block" => 1}].each do |address|
        expect(described_class.target(address)).to(be_nil, address.inspect)
      end
    end

    it "finds the part an address points at, and nothing past the end" do
      expect(described_class.part(blocks, described_class.target({"block" => 1, "line" => 1}))["zh"]).to(
        eq("本週六上午九點到下午三點停水。")
      )
      expect(described_class.part(blocks, described_class.target({"block" => 9, "line" => 0}))).to(be_nil)
      expect(described_class.part(blocks, described_class.target({"block" => 1, "line" => 9}))).to(be_nil)
    end
  end
end
