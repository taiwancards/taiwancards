# frozen_string_literal: true

module Huayu
  module CourseBlocks
    SPEECH = %w[dialogue message].freeze
    REGISTERS = %w[spoken written official].freeze
    REGISTER = {
      "dialogue" => "spoken",
      "message" => "spoken",
      "sign" => "written",
      "text" => "written",
      "notice" => "official",
      "form" => "official",
      "announcement" => "official"
    }.freeze
    PARTS = {
      "dialogue" => {"lines" => "line"},
      "message" => {"items" => "message"},
      "sign" => {"lines" => "line"},
      "announcement" => {"lines" => "line"},
      "notice" => {"title" => "title", "items" => "item", "closing" => "closing", "issuer" => "issuer"},
      "form" => {
        "issuer" => "issuer",
        "title" => "title",
        "fields" => "field",
        "rows" => "row",
        "handwriting" => "handwriting",
        "closing" => "closing"
      },
      "text" => {"title" => "title", "author" => "author", "paragraphs" => "paragraph", "signature" => "signature"}
    }.freeze
    KINDS = PARTS.keys.freeze
    REFERABLE = {"notice" => false, "form" => true}.freeze

    Target = Data.define(:block, :line, :lesson) do
      def initialize(block:, line:, lesson: nil) = super

      def address = {"lesson" => lesson, "block" => block, "line" => line}.compact
    end

    module_function

    def blocks(text)
      text = text.to_h
      return Array(text["blocks"]).map { |block| expanded(block) } if text.key?("blocks")

      [{"kind" => "dialogue", "lines" => Array(text["lines"])}]
    end

    def parts(block)
      PARTS.fetch(block["kind"].to_s, {}).flat_map do |key, role|
        Array.wrap(block[key]).map { |part| labelled(part).merge("role" => role) }
      end
    end

    def labelled(part) = part.key?("label") ? part.except("label").merge("zh" => part["label"]) : part

    def speech?(block) = SPEECH.include?(block["kind"].to_s)

    def register(block) = block["register"].presence || REGISTER[block["kind"].to_s]

    def lines(text) = blocks(text).select { |block| speech?(block) }.flat_map { |block| parts(block) }

    def all_parts(text) = blocks(text).flat_map { |block| parts(block) }

    def texts(part) = [part["zh"], part["value"]].compact_blank

    def target(address, lesson: nil)
      case address
      when Integer
        Target.new(block: 0, line: address, lesson:) unless address.negative?
      when Hash
        block = address.fetch("block", 0)
        line = address["line"]
        Target.new(block:, line:, lesson: address["lesson"] || lesson) if index?(block) && index?(line)
      end
    end

    def index?(value) = value.is_a?(Integer) && !value.negative?

    def part(blocks, target)
      block = target && blocks[target.block]
      block && parts(block)[target.line]
    end

    def gapped(text, gap) = text.to_s.sub(gap.to_s, CourseTasks::BLANK)

    def expanded(block)
      ref = block["ref"].presence
      return block unless ref && REFERABLE.key?(block["kind"])

      notice = TaiwanNotices.find(ref)
      return block if notice.nil? || notice.form? != REFERABLE.fetch(block["kind"])

      from_notice(notice).merge(block.except("ref"))
    end

    def from_notice(notice)
      shared = {
        "heading" => notice.kind,
        "title" => {"zh" => notice.zh, **notice.names.except("zh")},
        "issuer" => (notice.issuer if notice.issuer["zh"].present?),
        "closing" => notice.closing,
        "date" => notice.date,
        "doc" => notice.doc
      }
      items = notice.items.map { |item| {"zh" => item.zh, "mark" => item.mark.presence, **item.names}.compact }
      return shared.merge("kind" => "notice", "style" => notice.style, "items" => items).compact unless notice.form?

      fields = notice.fields.map do |field|
        {"label" => field.zh, "value" => field.value, "heading" => (true if field.heading?), **field.names}.compact
      end

      shared.merge("kind" => "form", "fields" => fields, "rows" => items).compact
    end
  end
end
