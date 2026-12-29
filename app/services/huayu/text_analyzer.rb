# frozen_string_literal: true

module Huayu
  class TextAnalyzer
    HAN = /\p{Han}/
    ALNUM = /[A-Za-z0-9]/
    DIGIT = /[0-9]/
    MAX_WORD = 8
    MERGE_SPAN = MAX_WORD
    TOKEN_KINDS = %i[word collocation measure_word character].freeze
    SEGMENTABLE = "NOT (data ? 'no_segment')"
    KIND_PREFERENCE = %i[word collocation measure_word character].freeze
    TWIN_SHAPE = /\A[\p{Han}A-Za-z0-9]+\z/
    TITLE = "長"
    OFFICES = %w[局 處 署 區 縣 市 鄉 鎮 里].to_set.freeze
    TWIN_REJECTS = %w[臺電 臺聯 台兩].to_set.freeze

    Token = Data.define(:kind, :text, :lexeme, :chars, :tones, :said) do
      def initialize(kind:, text:, lexeme:, chars:, tones: nil, said: nil) = super

      def reading
        stored = said || lexeme&.reading_set&.first
        tones ? SpokenTones.respell(text, stored, tones) : SpokenTones.call(text, stored)
      end

      def zhuyin = reading.to_h["zhuyin"].presence

      def pinyin = PinyinSpelling.call(text, reading.to_h["pinyin"]).presence
    end

    class << self
      def vocabulary
        @vocabulary ||= {}
        @vocabulary[:zh_tw] ||= begin
          excluded = blocked
          entries = Lexeme
            .where(kind: %i[word collocation])
            .where("length(text) >= 2")
            .where(SEGMENTABLE)
            .pluck(:text)
            .to_set
          entries -= excluded
          words = (entries | SegmentationVocabulary.words) - excluded
          merges = merge_words(words)
          taken = -> (text) { words.include?(text) || merges.include?(text) || excluded.include?(text) }
          twins = taiwan_twins(entries, taken) | taiwan_twins(merges, taken)
          words |= twins.grep(ALNUM)
          spellings = VariantForms.unlisted_spellings.reject do |text, head|
            taken.call(text) || twins.include?(text) || excluded.include?(head)
          end

          words |= spellings.keys.grep(ALNUM)
          merges |= spellings.keys.grep_v(ALNUM)
          {
            words: words,
            max: [words.map(&:length).max || 2, MAX_WORD].min,
            mixed: mixed_pattern(words),
            merges: merges,
            twins: twins,
            spellings: spellings
          }
        end
      end

      def reset_vocabulary!
        @vocabulary = nil
      end

      private

      def blocked
        SegmentationBlocks.words | Lexeme.where("data ? 'no_segment'").pluck(:text).to_set
      end

      def taiwan_twins(texts, taken)
        texts
          .select { |text| text.match?(VariantForms::TAI_CHARS) && text.match?(TWIN_SHAPE) }
          .flat_map { |text| VariantForms.taiwan_twins(text) }
          .reject { |twin| TWIN_REJECTS.include?(twin) || taken.call(twin) }
          .to_set
      end

      def merge_words(words)
        bigrams = BigramFrequency.instance
        cards = Lexeme
          .where(kind: TOKEN_KINDS)
          .where("length(text) >= 2")
          .where(SEGMENTABLE)
          .pluck(:text)
        (cards | (SegmentationVocabulary.names & words).to_a)
          .reject { |text| words.include?(text) && (!bigrams.available? || bigrams.trained?(text)) }
          .to_set
      end

      def mixed_pattern(words)
        specials = words.reject { |word| word.each_char.all? { |char| char.match?(HAN) } }
        return nil if specials.empty?

        parts = specials.sort_by { |word| -word.length }.map do |word|
          head = word[0].match?(ALNUM) ? "(?<![A-Za-z0-9])" : ""
          tail = word[-1].match?(ALNUM) ? "(?![A-Za-z0-9])" : ""
          head += "(?<![0-9][.,:])" if word[0].match?(DIGIT)
          tail += "(?![.,:][0-9])" if word[-1].match?(DIGIT)
          "#{head}#{Regexp.escape(word)}#{tail}"
        end

        Regexp.new(parts.join("|"))
      end
    end

    attr_reader :place_spans

    def initialize(locale: I18n.locale)
      @locale = locale
    end

    def analyze(text)
      analyze_lines([text]).first || []
    end

    def analyze_lines(lines, places: false)
      batches = Array(lines).map do |line|
        line = line.to_s.strip
        line.blank? ? [] : tokenize(line, known_words)
      end

      batches = merge_longest(batches)
      index = index_for(batches)
      analyzed = batches.map { |tokens| said(build(tokens, index)) }
      @place_spans = PlaceSpans.new.call(analyzed) if places
      analyzed
    end

    def analyze_map(lines, places: false)
      lines = Array(lines).uniq
      analyze_lines(lines, places:).each_with_index.to_h { |tokens, index| [lines[index], tokens] }
    end

    def analyze_cuts(cuts)
      batches = Array(cuts).map { |pieces| pieces.map { |text| [text.length > 1 ? :word : :char, text] } }
      index = index_for(batches)
      batches.map { |tokens| said(build(tokens, index)) }
    end

    def segment(text, excluding: nil)
      segment_lines([text], excluding:).first || []
    end

    def segment_lines(texts, excluding: nil)
      words = known_words
      words -= [excluding] if excluding && words.include?(excluding)

      batches = Array(texts).map do |text|
        text = text.to_s.strip
        text.blank? ? [] : tokenize(text, words)
      end

      merge_longest(batches, excluding:).map do |tokens|
        tokens.filter_map { |kind, text| text unless kind == :literal }
      end
    end

    private

    def known_words
      @known_words ||= begin
        cached = self.class.vocabulary
        @max = cached[:max]
        cached[:words]
      end
    end

    MONTH_HEADS = %w[正 一 二 三 四 五 六 七 八 九 十 十一 十二].to_set.freeze
    private_constant :MONTH_HEADS
    DAY_TAILS = %w[一 二 三 四 五 六 七 八 九 十].to_set.freeze
    private_constant :DAY_TAILS
    TALLY_TAILS = %w[一 二 三 四 五 六 七 八 九 十 兩 幾 每 這 那 哪 第 半 多 數 整 首 末]
      .to_set
      .freeze
    private_constant :TALLY_TAILS
    COUNT_TAIL = /[\p{Nd}一二兩三四五六七八九十百千萬億幾每這那哪某整半多]\s*\z/
    private_constant :COUNT_TAIL
    STOLEN_HEADS = {
      %w[在家 裡] => %w[在 家裡],
      %w[到家 裡] => %w[到 家裡],
      %w[回家 裡] => %w[回 家裡],
      %w[離家 裡] => %w[離 家裡]
    }.freeze
    private_constant :STOLEN_HEADS
    CAR_SIDES = %w[內 外].to_set.freeze
    private_constant :CAR_SIDES

    def tokenize(text, words)
      pattern = self.class.vocabulary[:mixed]
      return normalize(tokenize_plain(text, words)) if pattern.nil?

      result = []
      cursor = 0
      text.scan(pattern) do
        match = Regexp.last_match
        result.concat(tokenize_plain(text[cursor...match.begin(0)], words)) if match.begin(0) > cursor
        result << [:word, match[0]]
        cursor = match.end(0)
      end

      result.concat(tokenize_plain(text[cursor..], words)) if cursor < text.length
      normalize(result)
    end

    def normalize(tokens)
      out = []
      index = 0

      while index < tokens.length
        kind, text = tokens[index]
        second = tokens[index + 1]
        third = tokens[index + 2]

        if (pieces = STOLEN_HEADS[[text, second&.last]])
          out << [:char, pieces.first] << [:word, pieces.last]
          index += 2
        elsif kind != :literal &&
            second &&
            second[1] == "月初" &&
            MONTH_HEADS.include?(text) &&
            third &&
            DAY_TAILS.include?(third[1])
          out << [:word, "#{text}月"] << [:word, "初#{third[1]}"]
          index += 3
        elsif text == "離" && second && second[1] == "家" && third && third[1] == "裡"
          out << [:char, "離"] << [:word, "家裡"]
          index += 3
        elsif text == "住口" && second && second[1] == "鼻" && out.last&.first == :char
          out << [:word, "#{out.pop.last}住"] << [:word, "口鼻"]
          index += 2
        elsif text == "出" && second && second[1] == "車" && third && CAR_SIDES.include?(third[1])
          out << [:char, "出"] << [:word, "車#{third[1]}"]
          index += 3
        elsif text == "後背" && second && second[1] == "包裝"
          out << [:word, "後背包"] << [:char, "裝"]
          index += 2
        elsif text == "後" && second && second[1] == "背" && third && third[1] == "包裝"
          out << [:word, "後背包"] << [:char, "裝"]
          index += 3
        elsif text == "媽" && second && second[1] == "祖廟"
          out << [:word, "媽祖"] << [:char, "廟"]
          index += 2
        elsif text == "好" && second && second[1] == "兄弟" && third && third[1] == "們"
          out << [:word, "好兄弟"]
          index += 2
        elsif text == "首" && second && second[1] == "都是" && TALLY_TAILS.exclude?(out.last&.last.to_s[-1])
          out << [:word, "首都"] << [:char, "是"]
          index += 2
        elsif text == "在地" && second && second[1] == "上"
          out << [:char, "在"] << [:word, "地上"]
          index += 2
        elsif text == "第" && second && second[1] == "三" && third && third[1] == "者"
          out << [:word, "第三者"]
          index += 3
        elsif text == "一" && second && second[1] == "共有"
          out << [:word, "一共"] << [:char, "有"]
          index += 2
        elsif text == "分" && second && second[1] == "開放" && !counted?(out.last)
          out << [:word, "分開"] << [:char, "放"]
          index += 2
        elsif text == "天份" && counted?(out.last)
          out << [:char, "天"] << [:char, "份"]
          index += 1
        elsif text == "個人" && counted?(out.last)
          out << [:char, "個"] << [:char, "人"]
          index += 1
        else
          out << tokens[index]
          index += 1
        end
      end

      out
    end

    def counted?(token) = token&.last&.match?(COUNT_TAIL)

    def tokenize_plain(text, words)
      result = []
      run = +""
      literal = +""

      flush_run = -> do
        next if run.empty?

        segment_run(run.chars, words).each do |piece|
          result << [piece.length > 1 ? :word : :char, piece]
        end

        run = +""
      end

      text.each_char do |char|
        if char.match?(HAN)
          unless literal.empty?
            result << [:literal, literal]
            literal = +""
          end

          run << char
        else
          flush_run.call
          literal << char
        end
      end

      flush_run.call
      result << [:literal, literal] unless literal.empty?
      result
    end

    def segment_run(chars, words)
      bigrams = BigramFrequency.instance
      return segment_run_unigram(chars, words) unless bigrams.available?

      length = chars.length
      best = Array.new(length + 1) { {} }
      best[0][BigramFrequency::START] = [0.0, nil, nil]

      (1..length).each do |stop|
        first = [1, stop - @max + 1].max
        (first..stop).each do |start|
          previous = best[start - 1]
          next if previous.empty?

          token = chars[start - 1, stop - start + 1].join
          next if token.length > 1 && words.exclude?(token)

          previous.each do |context, (cost, _, _)|
            total = cost + bigrams.cost(context, token)
            current = best[stop][token]
            best[stop][token] = [total, start - 1, context] if current.nil? || total < current[0]
          end
        end
      end

      return [] if best[length].empty?

      token = best[length].min_by { |_, entry| entry[0] }.first
      pieces = []
      stop = length
      while stop.positive?
        _, start, context = best[stop][token]
        pieces.unshift(chars[start, stop - start].join)
        stop = start
        token = context
      end

      pieces
    end

    def segment_run_unigram(chars, words)
      length = chars.length
      best = Array.new(length + 1, Float::INFINITY)
      back = Array.new(length + 1, 0)
      best[0] = 0.0
      frequency = WordFrequency.instance

      (1..length).each do |stop|
        first = [1, stop - @max + 1].max
        (first..stop).each do |start|
          previous = best[start - 1]
          next if previous.infinite?

          token = chars[start - 1, stop - start + 1].join
          cost = if token.length == 1
            frequency.char_cost(token)
          elsif words.include?(token)
            frequency.word_cost(token)
          else
            next
          end

          total = previous + cost
          if total < best[stop]
            best[stop] = total
            back[stop] = start - 1
          end
        end
      end

      pieces = []
      stop = length
      while stop.positive?
        start = back[stop]
        pieces.unshift(chars[start, stop - start].join)
        stop = start
      end

      pieces
    end

    def merge_longest(batches, excluding: nil)
      vocabulary = self.class.vocabulary
      merges = vocabulary[:merges]
      twins = vocabulary[:twins]
      batches = batches.map { |tokens| fold(tokens, merges, excluding) } unless merges.empty?
      return batches if twins.empty?

      rivals = vocabulary.values_at(:words, :merges, :twins)
      batches.map { |tokens| fold(tokens, twins, excluding, rivals:, reach: tai_reach(tokens)) }
    end

    def tai_reach(tokens)
      last = nil
      tokens.each_index.reverse_each.with_object(Array.new(tokens.length)) do |index, reach|
        last = index if tokens[index].last.match?(VariantForms::TAI_CHARS)
        reach[index] = !last.nil? && last - index < MERGE_SPAN
      end
    end

    def fold(tokens, known, excluding, rivals: nil, reach: nil)
      out = []
      index = 0

      while index < tokens.length
        span = reach && !reach[index] ? nil : longest_span(tokens, index, known, excluding)
        span = nil if span && rivals && contested?(tokens, index, span, rivals)
        if span
          out << [:word, tokens[index..span].map(&:last).join]
          index = span + 1
        else
          out << tokens[index]
          index += 1
        end
      end

      out
    end

    def longest_span(tokens, start, known, excluding)
      return nil if tokens[start].first == :literal

      text = +""
      best = nil
      (start...[start + MERGE_SPAN, tokens.length].min).each do |stop|
        break if tokens[stop].first == :literal

        text += tokens[stop].last
        break if text.length > MAX_WORD

        next if stop == start || text == excluding
        next if text.length > 2 && title?(tokens, stop + 1, known)

        best = stop if known.include?(text) || (text.length == 2 && title?(tokens, stop, known))
      end

      best
    end

    def title?(tokens, index, known)
      return false unless tokens[index]&.last == TITLE && OFFICES.include?(tokens[index - 1].last[-1])

      following = tokens[index + 1]
      return true if following.nil? || following.first == :literal

      longer = "#{TITLE}#{following.last}"
      known_words.exclude?(longer) && known.exclude?(longer)
    end

    def contested?(tokens, start, stop, rivals)
      [[start - 1, start], [stop, stop + 1]].any? do |left, right|
        next false if left.negative? || right >= tokens.length

        pair = tokens.values_at(left, right)
        next false if pair.any? { |kind, _| kind == :literal }

        text = pair.map(&:last).join
        rivals.any? { |set| set.include?(text) }
      end
    end

    def index_for(batches)
      han_texts = batches.flat_map { |tokens| tokens.filter_map { |kind, text| text unless kind == :literal } }.uniq
      return {lexemes: {}, chars: {}} if han_texts.empty?

      heads = self.class.vocabulary[:spellings].slice(*han_texts)
      lexemes = Lexeme
        .where(kind: TOKEN_KINDS)
        .index_by_spelling(han_texts | heads.values, preference: KIND_PREFERENCE)
      heads.each { |text, head| lexemes[text] ||= lexemes[head] if lexemes[head] }
      char_texts = han_texts.flat_map(&:chars).uniq - lexemes.keys
      chars = lexemes.select { |text, lexeme| text.length == 1 && lexeme.character? }
      chars = chars.merge(Lexeme.where(kind: :character, text: char_texts).index_by(&:text))
      {lexemes:, chars:}
    end

    def said(tokens)
      text = tokens.map(&:text).join
      return tokens unless SpokenTones.changing?(text)

      tokens = tokens.zip(SpokenReading.in_context(text, tokens.map(&:text))).map { |token, said| token.with(said:) }
      units = tokens.map { |token| [token.text, token.said || token.lexeme&.reading_set&.first] }
      tokens.zip(SpokenTones.across(text, units)).map do |token, tones|
        tones ? token.with(tones:) : token
      end
    end

    def build(tokens, index)
      lexemes = index[:lexemes]
      chars = index[:chars]

      tokens.map do |kind, text|
        next Token.new(kind: :literal, text:, lexeme: nil, chars: []) if kind == :literal

        components = text.chars.filter_map { |char| chars[char] }
        Token.new(kind:, text:, lexeme: lexemes[text], chars: components)
      end
    end
  end
end
