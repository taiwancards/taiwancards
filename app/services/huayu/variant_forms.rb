# frozen_string_literal: true

module Huayu
  class VariantForms
    TAI = %w[檯 臺 台].freeze
    TAIWAN_TAI = %w[檯 臺 台].freeze
    PLAIN_TAI = %w[檯 台 臺].freeze
    TAI_CHARS = /[台臺]/
    ALWAYS_TAIWAN_AFTER = "灣北"
    STAGES = "櫃舞平月後站陽窗講看擂吧戲歌亭樓燭燈硯妝理布手席令揮備告劑號班衛詢證通駛務記報播聞視電象文望景火魚"
    MORE_STAGES = "灶露炮砲跳拳鏡神祭頭刑獎射作術制銀帳換轉高上下登底滿如兄"
    PLACES_ELSEWHERE = "仙茅蒙天煙邢"
    COUNTERS = "一二兩三四五六七八九十百千萬幾數多每整單這那哪"
    NOT_TAIWAN_BEFORE = [STAGES, MORE_STAGES, PLACES_ELSEWHERE, COUNTERS].join
    STAGE_WORDS = "詞階長數地子燈上下柱布面秤鐘曆座基榭球步口前風車扇鉗戲"
    HONORIFICS = "端鑒篆鼎甫啟照駕"
    MAINLAND_PLACES = "州山兒"
    NOT_TAIWAN_AFTER = [STAGE_WORDS, HONORIFICS, MAINLAND_PLACES].join
    TO_TAIWAN = "來訪抵返回赴離旅在駐留居滯遊全對親反挺援保護愛賣擾繞犯攻侵治據"
    TAIWAN = /
      [臺台](?=[#{ALWAYS_TAIWAN_AFTER}])
      | (?<![#{NOT_TAIWAN_BEFORE}])[臺台](?=[^#{NOT_TAIWAN_AFTER}])
      | (?<=[#{TO_TAIWAN}])[臺台]\z
    /x

    GROUPS = [
      TAI,
      %w[裡 裏],
      %w[麵 麪],
      %w[汙 污],
      %w[戶 户],
      %w[衛 衞],
      %w[兌 兑],
      %w[峰 峯],
      %w[群 羣],
      %w[溫 温],
      %w[床 牀],
      %w[脣 唇]
    ].freeze

    WORDS = [
      %w[手錶 手表],
      %w[老闆 老板],
      %w[老闆娘 老板娘],
      %w[枴杖 拐杖 柺杖],
      %w[噩耗 惡耗],
      %w[占上風 佔上風],
      %w[振振有辭 振振有詞],
      %w[千錘百鍊 千錘百煉],
      %w[伺機而動 俟機而動],
      %w[上升 上昇],
      %w[布告欄 佈告欄],
      %w[家具 傢俱],
      %w[雇主 僱主],
      %w[充分 充份],
      %w[受僱 受雇],
      %w[僱用 雇用],
      %w[古蹟 古跡],
      %w[天分 天份],
      %w[坐落 座落],
      %w[情慾 情欲],
      %w[食慾 食欲],
      %w[性慾 性欲],
      %w[求知慾 求知欲],
      %w[黴菌 霉菌],
      %w[烙賽 落賽],
      %w[總鋪師 總舖師],
      %w[笑筊 笑杯],
      %w[知識分子 知識份子],
      %w[大部分 大部份],
      %w[飄洋過海 漂洋過海],
      %w[捆綁 綑綁],
      %w[接著 接着],
      %w[沉重 沈重],
      %w[沉默 沈默],
      %w[劃分 畫分],
      %w[羨慕 羡慕],
      %w[詞彙 辭彙],
      %w[飢餓 饑餓],
      %w[瘦金體 瘦金書],
      %w[摹寫 模寫],
      %w[手跡 手蹟],
      %w[摹本 模本],
      %w[卷軸 捲軸],
      %w[玄祕塔碑 玄秘塔碑],
      %w[谿山行旅圖 溪山行旅圖],
      %w[伙房 夥房],
      %w[紋面 文面],
      %w[總鋪師 總舖師],
      %w[八二三炮戰 八二三砲戰],
      %w[金門炮戰 金門砲戰],
      %w[砲戰 炮戰],
      %w[福佬話 鶴佬話],
      %w[諧音梗 諧音哏],
      %w[臺灣台語 台灣台語 臺灣臺語],
      %w[刈包 割包],
      %w[爌肉飯 控肉飯 焢肉飯],
      %w[炮臺 砲臺 炮台 砲台],
      %w[統籌分配款 統籌分配稅款],
      %w[嘴砲 嘴炮],
      %w[板規 版規],
      %w[每週 每周],
      %w[電線桿 電線杆],
      %w[當鋪 當舖],
      %w[閨蜜 閨密],
      %w[瑜珈 瑜伽],
      %w[博弈 博奕],
      %w[碎念 碎唸],
      %w[碎碎念 碎碎唸],
      %w[秘笈 祕笈],
      %w[版主 板主],
      %w[世界盃 世界杯],
      %w[大砲 大炮],
      %w[凶宅 兇宅],
      %w[紓壓 舒壓],
      %w[要嘛 要麼],
      %w[癡情 痴情],
      %w[空姐 空姊],
      %w[櫃姐 櫃姊],
      %w[恐怖分子 恐怖份子],
      %w[淋濕 淋溼],
      %w[神鵰俠侶 神雕俠侶],
      %w[高材生 高才生],
      %w[買帳 買賬],
      %w[帳冊 賬冊]
    ].freeze

    FORMS = GROUPS.flat_map { |group| group.map { |char| [char, group] } }.to_h.freeze
    RANKS = GROUPS.flat_map { |group| group.each_with_index.map { |char, index| [char, index] } }.to_h.freeze
    CURATED = "huayu/taiwan_everyday.json"
    SPELLINGS = 27
    LAST = Float::INFINITY

    def initialize(user:)
      @user = user
    end

    def call(lexeme)
      texts = spellings(lexeme.text)
      return [] if texts.empty?

      rows = Lexeme
        .visible_to(@user)
        .where(kind: Lexeme::DICTIONARY_KINDS, text: texts)
        .includes(:senses)
        .order(:kind)
        .uniq(&:text)
      rows.size > 1 ? rows.sort_by { |row| rank(row) } : []
    end

    def spellings(text)
      self.class.word_forms.fetch(text.to_s) { glyph_spellings(text.to_s) }
    end

    def family(text) = spellings(text).min || text

    def standing(text) = [glyphs(text), text]

    def taiwan?(text) = text.to_s.match?(TAIWAN)

    def self.word_forms
      @word_forms ||= (curated_words + WORDS).flat_map { |group| group.map { |text| [text, group] } }.to_h.freeze
    end

    def self.curated_words
      JsonData.new(CURATED, default: []).value.filter_map do |row|
        variants = Array(row["variants"]).compact_blank - [row["text"]]
        [row["text"], *variants] if variants.any?
      end
    end

    def self.reset! = @word_forms = nil

    def self.unlisted_spellings
      forms = word_forms
      listed = Lexeme
        .where(kind: Lexeme::DICTIONARY_KINDS, text: forms.keys)
        .where(restricted: false)
        .pluck(:text, :readings)
        .to_h
      loose = forms.keys.filter_map do |text|
        next if text.length < 2 || listed.key?(text)

        head = forms[text].find { |form| listed.key?(form) && form.length == text.length }
        [text, head] if head
      end

      sounds = character_sounds(loose.flat_map { |text, _| text.chars })
      loose.select { |text, head| same_sound?(text, listed[head], sounds) }.to_h
    end

    def self.character_sounds(chars)
      Lexeme
        .where(kind: :character, text: chars.uniq)
        .pluck(:text, :readings, Arel.sql("data -> 'readings'"))
        .to_h { |text, main, others| [text, [main, *others].flat_map { |row| bare_syllables(row) }.to_set] }
    end

    def self.same_sound?(text, reading, sounds)
      syllables = bare_syllables(reading)
      return false unless syllables.length == text.length

      text.chars.zip(syllables).all? { |char, syllable| sounds[char]&.include?(syllable) }
    end

    def self.bare_syllables(reading)
      reading.to_h["zhuyin"].to_s.delete("ˊˇˋ˙").split
    end

    private_class_method :character_sounds, :same_sound?, :bare_syllables

    def self.tai_twins(text)
      text = text.to_s
      return [] if text.length < 2 || !text.match?(TAI_CHARS)

      [text.tr("台", "臺"), text.tr("臺", "台")].uniq - [text]
    end

    def self.lookup(index, text)
      index.fetch(text) { tai_twins(text).filter_map { |twin| index[twin] }.first }
    end

    def self.taiwan_twins(text)
      text.to_s.match?(TAIWAN) ? tai_twins(text) : []
    end

    private

    def rank(lexeme)
      [glyphs(lexeme.text), -lexeme.senses.size, lexeme.freq_rank || LAST, lexeme.text]
    end

    def glyph_spellings(text)
      chars = text.each_char.to_a
      return [] if chars.length < 2 || chars.none? { |char| FORMS.key?(char) }

      options = chars.map { |char| FORMS[char] || [char] }
      return [] if options.reduce(1) { |carry, forms| carry * forms.length } > SPELLINGS

      options.first.product(*options.drop(1)).map(&:join)
    end

    def glyphs(text)
      taiwan = taiwan_positions(text)

      self.class.word_forms.fetch(text, []).index(text).to_i +
        text.each_char.with_index.sum { |char, index| glyph_rank(char, taiwan.include?(index)) }
    end

    def glyph_rank(char, taiwan)
      return RANKS.fetch(char, 0) unless TAI.include?(char)

      (taiwan ? TAIWAN_TAI : PLAIN_TAI).index(char)
    end

    def taiwan_positions(text)
      text.to_enum(:scan, TAIWAN).map { Regexp.last_match.begin(0) }.to_set
    end
  end
end
