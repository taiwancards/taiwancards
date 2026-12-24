# frozen_string_literal: true

module Site
  class Showcase
    Passage = Data.define(:key, :text, :kinds)
    Example = Data.define(:passage, :tokens) do
      def key = passage.key

      def kind(token) = passage.kinds[token.text]

      def highlights = tokens.select { |token| kind(token) && token.lexeme }.uniq(&:text)
    end

    PASSAGES = [
      Passage.new(
        key: "market",
        text: "今天不用跑雪隧，就可以買到正港三星蔥還有越嚼越香的宜蘭鴨賞，真是太方便啦，期待下個場次再來找好康。",
        kinds: {
          "雪隧" => "abbreviation",
          "正港" => "hokkien",
          "三星蔥" => "food",
          "宜蘭" => "place",
          "鴨賞" => "food",
          "好康" => "hokkien"
        }.freeze
      ),
      Passage.new(
        key: "train",
        text: "臺鐵去年賣了快要900萬個便當，這不簡單啦！全臺灣最大間的便當店就是臺鐵。",
        kinds: {"臺鐵" => "abbreviation", "便當" => "food", "間" => "everyday", "便當店" => "everyday"}.freeze
      ),
      Passage.new(
        key: "typhoon",
        text: "各地的網友無不在臉書上敲碗，盛讚各地的首長長得很帥或長得很美，就是希望放颱風假的時候可以從寬認定……",
        kinds: {"敲碗" => "slang", "首長" => "everyday", "颱風假" => "everyday", "從寬" => "everyday"}.freeze
      ),
      Passage.new(
        key: "chips",
        text: "我們看到臺積電2023年臺灣廠區的新生兒有2,463人，占我們新生兒比例的1.8%，它是民間公司耶！",
        kinds: {"臺積電" => "abbreviation", "廠區" => "everyday", "新生兒" => "everyday", "耶" => "everyday"}.freeze
      )
    ].freeze

    WORDS_PER_TILE = 4

    TILES = {
      places: %w[司馬庫斯 金瓜石 玉里 九份 蘭嶼],
      history: %w[二二八事件 解嚴 黨外 邦交國],
      life: %w[健保 里長 辦桌 鹹酥雞],
      faith: %w[媽祖 普渡 廟會 土地公],
      hokkien: %w[北七 母湯 歹勢 古早味],
      japanese: %w[運將 阿莎力 便當 歐巴桑],
      slang: %w[森77 天崩開局 是在哈囉],
      love: %w[暈船 天菜 一號 出櫃]
    }.freeze

    def examples
      @examples ||= PASSAGES
        .zip(Huayu::TextAnalyzer.new.analyze_lines(PASSAGES.map(&:text)))
        .map { |passage, tokens| Example.new(passage:, tokens:) }
    end

    def words(tile) = TILES.fetch(tile).filter_map { |text| entries[text] }.first(WORDS_PER_TILE)

    private

    def entries
      @entries ||= Lexeme
        .unrestricted
        .where(kind: Lexeme::DICTIONARY_KINDS)
        .index_by_spelling(TILES.values.flatten, preference: Lexeme::DICTIONARY_KINDS)
    end
  end
end
