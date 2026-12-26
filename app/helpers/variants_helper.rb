# frozen_string_literal: true

module VariantsHelper
  SECTIONS = %w[reading glyph word].freeze

  READINGS = [
    ["垃圾", "lèsè", "ㄌㄜˋ ㄙㄜˋ", "lājī"],
    ["星期", "xīngqí", "ㄒㄧㄥ ㄑㄧˊ", "xīngqī"],
    ["期待", "qídài", "ㄑㄧˊ ㄉㄞˋ", "qīdài"],
    ["危險", "wéixiǎn", "ㄨㄟˊ ㄒㄧㄢˇ", "wēixiǎn"],
    ["企業", "qìyè", "ㄑㄧˋ ㄧㄝˋ", "qǐyè"],
    ["蝸牛", "guāniú", "ㄍㄨㄚ ㄋㄧㄡˊ", "wōniú"],
    ["混淆", "hùnyáo", "ㄏㄨㄣˋ ㄧㄠˊ", "hùnxiáo"],
    ["曝光", "pùguāng", "ㄆㄨˋ ㄍㄨㄤ", "bàoguāng"],
    ["品質", "pǐnzhí", "ㄆㄧㄣˇ ㄓˊ", "pǐnzhì"],
    ["質量", "zhíliàng", "ㄓˊ ㄌㄧㄤˋ", "zhìliàng"],
    ["懸崖", "xuányái", "ㄒㄩㄢˊ ㄧㄞˊ", "xuányá"],
    ["攜帶", "xīdài", "ㄒㄧ ㄉㄞˋ", "xiédài"],
    ["突然", "túrán", "ㄊㄨˊ ㄖㄢˊ", "tūrán"],
    ["擁抱", "yǒngbào", "ㄩㄥˇ ㄅㄠˋ", "yōngbào"],
    ["究竟", "jiùjìng", "ㄐㄧㄡˋ ㄐㄧㄥˋ", "jiūjìng"],
    ["顫抖", "zhàndǒu", "ㄓㄢˋ ㄉㄡˇ", "chàndǒu"],
    ["暫時", "zhànshí", "ㄓㄢˋ ㄕˊ", "zànshí"],
    ["說服", "shuìfú", "ㄕㄨㄟˋ ㄈㄨˊ", "shuōfú"],
    ["癌症", "yánzhèng", "ㄧㄢˊ ㄓㄥˋ", "áizhèng"],
    ["頭髮", "tóufǎ", "ㄊㄡˊ ㄈㄚˇ", "tóufa"],
    ["大廈", "dàxià", "ㄉㄚˋ ㄒㄧㄚˋ", "dàshà"],
    ["血", "xiě", "ㄒㄧㄝˇ", "xuè"],
    ["和", "hàn", "ㄏㄢˋ", "hé"]
  ].freeze

  GLYPHS = [
    %w[裡 裏 裏 lǐ],
    %w[衛 衞 卫 wèi],
    %w[麵 麪 面 miàn],
    %w[汙 污 污 wū],
    %w[戶 户 户 hù],
    %w[兌 兑 兑 duì],
    %w[著 着 着 zhe],
    %w[峰 峯 峰 fēng],
    %w[群 羣 群 qún],
    %w[溫 温 温 wēn],
    %w[床 牀 床 chuáng],
    %w[脣 唇 唇 chún],
    %w[身分證 身份證 身份证 shēnfènzhèng]
  ].freeze

  WORDS = [
    ["taxi", "計程車", "jìchéngchē", "出租車", "的士", "德士"],
    ["bus", "公車", "gōngchē", "公交車", "巴士", "巴士"],
    ["scooter", "機車", "jīchē", "摩托車", "電單車", "摩哆"],
    ["bicycle", "腳踏車", "jiǎotàchē", "自行車", "單車", "腳車"],
    ["pineapple", "鳳梨", "fènglí", "菠蘿", "菠蘿", "黃梨"],
    ["potato", "馬鈴薯", "mǎlíngshǔ", "土豆", "薯仔", "馬鈴薯"],
    ["peanut", "土豆", "tǔdòu", "花生", "花生", "花生"],
    ["tomato", "番茄", "fānqié", "西紅柿", "番茄", "番茄"],
    ["instant_noodles", "泡麵", "pàomiàn", "方便麵", "即食麵", "快熟麵"],
    ["air_conditioning", "冷氣", "lěngqì", "空調", "冷氣", "冷氣"],
    ["software", "軟體", "ruǎntǐ", "軟件", "軟件", "軟件"],
    ["hardware", "硬體", "yìngtǐ", "硬件", "硬件", "硬件"],
    ["information", "資訊", "zīxùn", "信息", "資訊", "資訊"],
    ["internet", "網路", "wǎnglù", "網絡", "網絡", "網絡"],
    ["blog", "部落格", "bùluògé", "博客", "網誌", nil],
    ["wet_market", "菜市場", "càishìchǎng", "菜市場", "街市", "巴剎"],
    ["usb_drive", "隨身碟", "suíshēndié", "U盤", "手指", nil],
    ["program", "程式", "chéngshì", "程序", "程式", nil],
    ["mouse", "滑鼠", "huáshǔ", "鼠標", "滑鼠", "滑鼠"],
    ["printer", "印表機", "yìnbiǎojī", "打印機", "打印機", "打印機"],
    ["laser", "雷射", "léishè", "激光", "雷射", "雷射"],
    ["digital", "數位", "shùwèi", "數字", "數碼", "數碼"],
    ["quality", "品質", "pǐnzhí", "質量", "質素", "品質"],
    ["refrigerator", "冰箱", "bīngxiāng", "冰箱", "雪櫃", "冰箱"],
    ["ballpoint_pen", "原子筆", "yuánzǐbǐ", "圓珠筆", "原子筆", "圓珠筆"],
    ["text_message", "簡訊", "jiǎnxùn", "短信", "短訊", "簡訊"],
    ["plastic_bag", "塑膠袋", "sùjiāodài", "塑料袋", "膠袋", "塑膠袋"],
    ["good_morning", "早安", "zǎo'ān", "早上好", "早晨", "早安"],
    ["video", "影片", "yǐngpiàn", "視頻", nil, nil],
    ["toilet_paper", "衛生紙", "wèishēngzhǐ", "手紙", "廁紙", "衛生紙"]
  ].freeze
end
