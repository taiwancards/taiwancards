# frozen_string_literal: true

module Scans
  class Terms
    HAN = /\p{Han}/
    CLAUSE_MARK = /[，。！？；：、,.!?;:「」『』（）()\[\]【】《》〈〉]/
    EXAMPLE = 60

    def initialize(analyzer: Huayu::TextAnalyzer.new)
      @analyzer = analyzer
    end

    def call(text)
      @words = Hash.new(0)
      @characters = Hash.new(0)
      @unknown = {}
      @runs = {}
      lines = text.to_s.lines(chomp: true)
      @analyzer.analyze_lines(lines).each { |tokens| read(tokens) }
      {"words" => @words, "characters" => @characters, "unknown" => @unknown, "runs" => @runs}
    end

    private

    def read(tokens)
      @clause = +""
      @pending = []
      run = []
      tokens.each do |token|
        if token.kind == :literal
          run = close(run)
          token.text.each_char { |char| char.match?(CLAUSE_MARK) ? finish_clause : @clause << char }
          next
        end

        @clause << token.text
        count(token)
        if token.text.length == 1
          run << token.text
        else
          run = close(run)
        end
      end

      close(run)
      finish_clause
    end

    def count(token)
      token.text.each_char { |char| @characters[char] += 1 if char.match?(HAN) }
      if token.lexeme.nil?
        @pending << [@unknown, token.text] if token.text.match?(HAN)
      elsif token.text.length > 1
        @words[token.text] += 1
      end
    end

    def close(run)
      @pending << [@runs, run.join] if run.size > 1
      []
    end

    def finish_clause
      clause = @clause.squish
      @pending.each do |list, key|
        entry = list[key] ||= {"count" => 0, "example" => around(clause, key)}
        entry["count"] += 1
      end

      @clause = +""
      @pending = []
    end

    def around(clause, key)
      return clause if clause.length <= EXAMPLE

      start = [clause.index(key).to_i - ((EXAMPLE - key.length) / 2), 0].max
      clause[[start, clause.length - EXAMPLE].min, EXAMPLE]
    end
  end
end
