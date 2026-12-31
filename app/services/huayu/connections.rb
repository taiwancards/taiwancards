# frozen_string_literal: true

module Huayu
  class Connections
    NOTICES = 2
    FESTIVALS = 2
    TEA = %w[茶 茶葉].freeze
    NATURALIZATION = %w[
      歸化
      國籍
      國籍法
      定居
      居留證
      外僑居留證
      永久居留證
      身分證
      國民身分證
      戶籍
      戶政事務所
    ]
      .to_set
      .freeze

    class << self
      def laws(text)
        EverydayLaw
          .by_topic
          .flat_map { |topic, articles|
            articles.select { |article| article.about?(text) }.map { |article| [topic, article] }
          }
          .uniq(&:first)
      end

      def law_forms?(text) = EverydayLaw.forms.any? { |form| form.term == text }

      def festivals(text, today)
        Festivals.upcoming(today).map(&:first).select { |festival| festival.words.include?(text) }.first(FESTIVALS)
      end

      def notices(text)
        TaiwanNotices.all.select { |notice| [notice.zh, *notice.fields.map(&:zh)].include?(text) }.first(NOTICES)
      end

      def nutrition(text)
        Nutrition::TABLES.keys.select { |area|
          Nutrition::TOPICS[area].include?(text) ||
            Nutrition.table(area).any? { |_group, rows| rows.any? { |row| row.word == text } }
        }
      end

      def tea?(text) = TEA.include?(text) || [*TeaClasses.classes, *TeaClasses.scale].any? { |row| row.text == text }

      def holiday?(text)
        Holidays.all.any? { |entry| [entry.traditional, *entry.aka.pluck("traditional")].include?(text) } ||
          Holidays.word_texts.include?(text)
      end

      def station?(text) = MetroMap.cities.any? { |city| city.stations.any? { |station| station.word == text } }

      def naturalization?(text) = NATURALIZATION.include?(text)

      def wenyan(text) = WenyanLessons.lessons.select { |lesson| lesson.about?(text) }

      def calligraphy?(text)
        Calligraphy.listed.include?("words") && Calligraphy.term_groups.any? { |group| group.terms.include?(text) }
      end
    end
  end
end
