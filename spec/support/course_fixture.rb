# frozen_string_literal: true

module CourseFixture
  LINES = [
    {
      "who" => "安安",
      "zh" => "你好！你是{name}嗎？",
      "en" => "Hi! Are you {name}?",
      "ru" => "Привет! Ты {name}?",
      "grammar" => ["ma"]
    },
    {
      "who" => "我",
      "zh" => "對，我是{country}人。",
      "en" => "Yes, I am from {country}.",
      "ru" => "{country:from}. Да."
    },
    {
      "who" => "安安",
      "zh" => "歡迎！你要喝什麼？",
      "en" => "Welcome! What would you like to drink?",
      "ru" => "Добро пожаловать! Что будешь пить?"
    },
    {
      "who" => "我",
      "zh" => "我要喝茶，謝謝。",
      "en" => "Tea, please. Thanks.",
      "ru" => "Чай, спасибо."
    },
    {"who" => "安安", "zh" => "不會！", "en" => "Sure thing!", "ru" => "Да не за что!"}
  ].freeze

  DATA = {
    "stages" => [
      {
        "slug" => "novice1",
        "band" => "TOCFL Novice 1",
        "order" => 1,
        "en" => {"title" => "First weeks"},
        "ru" => {"title" => "Первые недели"}
      },
      {"slug" => "novice2", "band" => "TOCFL Novice 2", "order" => 2, "en" => {"title" => "Settling in"}}
    ],
    "speakers" => {
      "我" => {"learner" => true, "en" => "You", "ru" => "Вы"},
      "安安" => {"en" => "An-an", "ru" => "Ан-ан"}
    },
    "culture" => [
      {"slug" => "line-app", "en" => {"title" => "Everyone is on LINE", "body" => "Phone numbers are for banks."}},
      {"slug" => "night-markets", "en" => {"title" => "Night markets", "body" => "Go late and go hungry."}}
    ],
    "lessons" => [
      {
        "slug" => "hello",
        "number" => 1,
        "stage" => "novice1",
        "zh_title" => "你好",
        "title" => {"en" => "Hello, {name}", "ru" => "Привет"},
        "situation" => {
          "en" => "Your first evening in the flat.",
          "ru" => "Первый вечер в квартире."
        },
        "say" => 3,
        "text" => {"kind" => "dialogue", "lines" => LINES},
        "vocabulary" => [
          {
            "zh" => "你好",
            "pos" => "phr.",
            "tier" => "list",
            "zhuyin" => "ㄋㄧˇ ㄏㄠˇ",
            "pinyin" => "nǐ hǎo",
            "en" => "hello",
            "ru" => "привет"
          },
          {
            "zh" => "歡迎",
            "pos" => "v.",
            "tier" => "life",
            "en" => "welcome",
            "ru" => "добро пожаловать"
          },
          {
            "zh" => "甚麼",
            "pos" => "pron.",
            "tier" => "later",
            "form_of" => "什麼",
            "en" => "what",
            "ru" => "что"
          }
        ],
        "grammar" => [{"slug" => "ma"}],
        "usage" => [
          {
            "zh" => "你好",
            "en" => "A neutral greeting for a first meeting.",
            "ru" => "Нейтральное приветствие."
          },
          {
            "zh" => "不會",
            "street" => "不會",
            "standard" => "不客氣",
            "en" => "The everyday answer to thanks.",
            "ru" => "Обычный ответ на спасибо."
          }
        ],
        "culture" => "line-app",
        "tasks" => [],
        "exercises" => [
          {
            "kind" => "situation",
            "gloss" => {"en" => "Someone thanks you."},
            "options" => ["謝謝！", "不會！", "你好！", "請進！"],
            "answer" => 1
          },
          {
            "kind" => "cloze",
            "zh" => "你好！你是安安＿＿？",
            "gloss" => {"en" => "Hi! Are you An-an?"},
            "options" => ["呢", "嗎", "很", "也"],
            "answer" => 1,
            "grammar" => "ma"
          }
        ]
      },
      {
        "slug" => "where-from",
        "number" => 2,
        "stage" => "novice1",
        "zh_title" => "你是哪國人",
        "title" => {"en" => "Where from"},
        "situation" => {"en" => "A neighbour asks."},
        "text" => {"kind" => "dialogue", "lines" => LINES.last(2)},
        "vocabulary" => [],
        "grammar" => [],
        "usage" => [],
        "culture" => "line-app",
        "tasks" => [],
        "exercises" => []
      },
      {
        "slug" => "scooters",
        "number" => 3,
        "stage" => "novice2",
        "zh_title" => "機車",
        "title" => {"en" => "Scooters"},
        "situation" => {},
        "text" => {"kind" => "dialogue", "lines" => LINES.last(2)},
        "vocabulary" => [],
        "grammar" => [],
        "usage" => [],
        "tasks" => [],
        "exercises" => []
      }
    ]
  }.freeze

  def self.said(zh, en, ru, **rest)
    {"zh" => zh, "en" => en, "ru" => ru, "vi" => en, "de" => en, "ind" => en, "ja" => en, **rest.transform_keys(&:to_s)}
  end

  def self.caption(en, ru) = said(nil, en, ru).except("zh")

  BLOCK_LESSON = {
    "slug" => "notice-board",
    "number" => 4,
    "stage" => "novice2",
    "zh_title" => "樓下的公告",
    "title" => {"en" => "The notice downstairs", "ru" => "Объявление внизу"},
    "situation" => {"en" => "A day of reading Taipei.", "ru" => "День, когда читаешь Тайбэй."},
    "say" => {"block" => 0, "line" => 1},
    "text" => {
      "blocks" => [
        {
          "kind" => "dialogue",
          "lines" => [
            said(
              "你看樓下的公告了嗎？",
              "Have you seen the notice downstairs?",
              "Ты видел объявление внизу?",
              who: "安安"
            ),
            said(
              "看了，星期六停水。",
              "I have. No water on Saturday.",
              "Видел, в субботу не будет воды.",
              who: "我"
            )
          ]
        },
        {
          "kind" => "notice",
          "heading" => "公告",
          "title" => said("停水通知", "Water outage notice", "Об отключении воды"),
          "about" => caption("Pinned up by the lift.", "Висит у лифта."),
          "items" => [
            said(
              "本週六上午九點到下午三點停水。",
              "No water this Saturday from 9 a.m. to 3 p.m.",
              "В эту субботу с 9 до 15 не будет воды.",
              mark: "一、"
            ),
            said(
              "請住戶先準備用水。",
              "Residents, please store water in advance.",
              "Жильцам просьба запастись водой.",
              mark: "二、"
            )
          ],
          "closing" => said(
            "造成不便，敬請見諒。",
            "We apologise for the inconvenience.",
            "Приносим извинения за неудобства."
          ),
          "issuer" => said("管理委員會", "Management committee", "Правление дома"),
          "glosses" => [said("住戶", "residents", "жильцы")]
        },
        {
          "kind" => "sign",
          "style" => "station",
          "place" => caption("On the platform", "На платформе"),
          "lines" => [
            said("往淡水", "To Tamsui", "До Даньшуя"),
            said("請勿飲食", "No eating or drinking", "Не есть и не пить")
          ]
        },
        {
          "kind" => "message",
          "app" => "LINE",
          "chat" => "group",
          "title" => "302室友",
          "items" => [
            said(
              "我今天晚上不回家吃飯。",
              "I won't be home for dinner tonight.",
              "Я сегодня не ужинаю дома.",
              who: "安安",
              time: "18:02"
            ),
            said(
              "好，我也不回去。",
              "OK, I won't be either.",
              "Ладно, я тоже.",
              who: "我",
              time: "18:05"
            )
          ]
        },
        {
          "kind" => "form",
          "style" => "order_sheet",
          "heading" => "點餐單",
          "title" => said("麵店點菜單", "Noodle shop order sheet", "Бланк заказа в лапшичной"),
          "fields" => [
            {"label" => "桌號", "value" => "5", **said(nil, "Table 5", "Стол 5").except("zh")},
            {
              "label" => "用餐方式",
              "value" => "■內用　□外帶",
              **said(nil, "Eat in or take out", "Здесь или с собой").except("zh")
            }
          ],
          "rows" => [
            said(
              "麻醬麵",
              "Sesame noodles",
              "Лапша с кунжутной пастой",
              options: %w[小 大],
              ticked: %w[小],
              price: "50／70"
            ),
            said("酸辣湯", "Hot and sour soup", "Кисло-острый суп", ticked: 2, price: "40"),
            said("燙青菜", "Blanched greens", "Отварная зелень", ticked: false, price: "40")
          ],
          "handwriting" => [said("不要辣", "Not spicy", "Не остро")]
        },
        {
          "kind" => "announcement",
          "source" => "public_address",
          "lines" => [
            said(
              "列車即將進站，請勿超越黃線。",
              "The train is arriving. Please stay behind the yellow line.",
              "Поезд прибывает. Не заходите за жёлтую линию."
            )
          ]
        },
        {
          "kind" => "text",
          "genre" => "diary",
          "title" => said("十月五日　晴", "5 October, sunny", "5 октября, ясно"),
          "paragraphs" => [
            said(
              "今天我第一次自己去麵店。",
              "Today I went to a noodle shop on my own for the first time.",
              "Сегодня я впервые сам сходил в лапшичную."
            ),
            said(
              "老闆說話很快，可是我都聽懂了。",
              "The owner talked fast, but I understood all of it.",
              "Хозяин говорил быстро, но я всё понял."
            )
          ],
          "signature" => said("{name}", "{name}", "{name}")
        },
        {"kind" => "form", "ref" => "invoice", "style" => "slip"}
      ]
    },
    "vocabulary" => [],
    "grammar" => [],
    "usage" => [],
    "culture" => "night-markets",
    "links" => [
      {"type" => "culture", "ref" => "line-app"},
      {"type" => "culture", "ref" => "night-markets"},
      {"type" => "notices", "ref" => "water_outage"},
      {"type" => "everyday", "ref" => "food/麵食"},
      {"type" => "phrases", "ref" => "eatery"},
      {"type" => "metro"}
    ],
    "recycle" => ["我"],
    "tasks" => [
      {"kind" => "cloze", "block" => 1, "line" => 1, "gap" => "停水", "wrong" => %w[停電 下雨 上班]},
      {"kind" => "reply", "block" => 3, "line" => 0, "wrong" => ["我在家。", "明天見。", "不用了。"]}
    ],
    "exercises" => [
      {
        "kind" => "cloze",
        "zh" => "本週六上午九點到下午三點＿＿。",
        "gloss" => {
          "en" => "No water this Saturday from 9 a.m. to 3 p.m.",
          "ru" => "В эту субботу с 9 до 15 не будет воды."
        },
        "options" => %w[停電 停水 下雨 上班],
        "answer" => 1,
        "target" => {"lesson" => "notice-board", "block" => 1, "line" => 1}
      },
      {
        "kind" => "reply",
        "zh" => "我今天晚上不回家吃飯。",
        "gloss" => {
          "en" => "I won't be home for dinner tonight.",
          "ru" => "Я сегодня не ужинаю дома."
        },
        "options" => ["我在家。", "好，我也不回去。", "明天見。", "不用了。"],
        "answer" => 1
      }
    ]
  }.freeze

  BLOCK_DATA = DATA.merge("lessons" => DATA["lessons"] + [BLOCK_LESSON]).freeze

  COUNTRIES = [
    {
      "code" => "TW",
      "group" => "top",
      "rank" => 1,
      "zh" => "臺灣",
      "en" => "Taiwan",
      "vi" => "Đài Loan",
      "ind" => "Taiwan",
      "ja" => "台湾",
      "ru" => {
        "name" => "Тайвань",
        "from" => "из Тайваня",
        "in" => "в Тайване",
        "to" => "в Тайвань"
      },
      "de" => {"name" => "Taiwan", "from" => "aus Taiwan", "in" => "in Taiwan", "to" => "nach Taiwan"}
    },
    {
      "code" => "DE",
      "group" => "europe",
      "rank" => 20,
      "zh" => "德國",
      "en" => "Germany",
      "vi" => "Đức",
      "ind" => "Jerman",
      "ja" => "ドイツ",
      "ru" => {
        "name" => "Германия",
        "from" => "из Германии",
        "in" => "в Германии",
        "to" => "в Германию"
      },
      "de" => {
        "name" => "Deutschland",
        "from" => "aus Deutschland",
        "in" => "in Deutschland",
        "to" => "nach Deutschland"
      }
    },
    {
      "code" => "AT",
      "group" => "europe",
      "zh" => "奧地利",
      "en" => "Austria",
      "vi" => "Áo",
      "ind" => "Austria",
      "ja" => "オーストリア",
      "ru" => {
        "name" => "Австрия",
        "from" => "из Австрии",
        "in" => "в Австрии",
        "to" => "в Австрию"
      },
      "de" => {
        "name" => "Österreich",
        "from" => "aus Österreich",
        "in" => "in Österreich",
        "to" => "nach Österreich"
      }
    },
    {
      "code" => "AD",
      "group" => "europe",
      "zh" => "安道爾",
      "en" => "Andorra",
      "vi" => "Andorra",
      "ind" => "Andorra",
      "ja" => "アンドラ",
      "ru" => {
        "name" => "Андорра",
        "from" => "из Андорры",
        "in" => "в Андорре",
        "to" => "в Андорру"
      },
      "de" => {"name" => "Andorra", "from" => "aus Andorra", "in" => "in Andorra", "to" => "nach Andorra"}
    },
    {
      "code" => "JP",
      "group" => "top",
      "rank" => 7,
      "zh" => "日本",
      "en" => "Japan",
      "vi" => "Nhật Bản",
      "ind" => "Jepang",
      "ja" => "日本",
      "ru" => {
        "name" => "Япония",
        "from" => "из Японии",
        "in" => "в Японии",
        "to" => "в Японию"
      },
      "de" => {"name" => "Japan", "from" => "aus Japan", "in" => "in Japan", "to" => "nach Japan"}
    }
  ].freeze

  def use_course_fixture(data = DATA)
    @course_fixture = true
    Huayu::CourseLessons.reset!
    allow(Huayu::CourseLessons::DATA).to(receive(:value).and_return(data))
  end

  def use_country_fixture(rows = COUNTRIES)
    allow(Huayu::CourseCountries::DATA).to(receive(:value).and_return(rows))
  end
end

RSpec.configure do |config|
  config.include(CourseFixture)
  config.after { Huayu::CourseLessons.reset! if @course_fixture }
end
