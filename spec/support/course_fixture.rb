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
