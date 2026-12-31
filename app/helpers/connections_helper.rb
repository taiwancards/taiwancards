# frozen_string_literal: true

module ConnectionsHelper
  Connection = Data.define(:section, :label, :path)

  def word_connections(lexeme)
    text = lexeme.text
    [
      *everyday_connections(lexeme),
      *Huayu::Connections.nutrition(text).map { |area|
        connection(
          "everyday",
          t("nutrition.tables.#{area}"),
          everyday_path(area:, open: "nutrition", anchor: "nutrition")
        )
      },
      (
        if Huayu::Connections.tea?(text)
          connection("everyday", t("everyday.tea.title"), everyday_path(area: "drinks", anchor: "tea"))
        end
      ),
      *Huayu::Connections.laws(text).map { |topic, article|
        connection("laws", t("laws.topics.#{topic}.name"), law_topic_path(topic:, anchor: article.slug))
      },
      (connection("laws", t("laws.forms"), laws_path(anchor: "forms")) if Huayu::Connections.law_forms?(text)),
      *Huayu::Connections.notices(text).map { |notice|
        connection(
          "notices",
          notice.name(I18n.locale),
          notices_situation_path(situation: notice.situation, anchor: notice.id)
        )
      },
      *Huayu::Connections.festivals(text, Date.current).map { |festival|
        connection("festivals", festival.name, festivals_path(anchor: festival.slug))
      },
      (connection("calendar", t("nav.item_lede.calendar"), calendar_path) if Huayu::Connections.holiday?(text)),
      (connection("medicine", t("nav.item_lede.medicine"), medicine_path) if lexeme.data["med"]),
      (connection("metro", t("nav.item_lede.metro"), metro_path) if Huayu::Connections.station?(text)),
      (
        if Huayu::Connections.calligraphy?(text)
          connection("calligraphy", t("nav.item_lede.calligraphy"), calligraphy_words_path)
        end
      ),
      *wenyan_connections(text),
      (
        if Huayu::Connections.naturalization?(text)
          connection("naturalization", t("naturalization.title"), naturalization_path)
        end
      )
    ].compact
  end

  private

  def connection(section, label, path) = Connection.new(section: t("nav.#{section}"), label:, path:)

  def wenyan_connections(text)
    return [] unless Locales.wenyan?

    Huayu::Connections.wenyan(text).map { |lesson|
      connection("wenyan", "#{lesson.zh} · #{lesson.title}", wenyan_lesson_path(id: lesson.slug))
    }
  end

  def everyday_connections(lexeme)
    areas = Array(lexeme.data["placements"]).pluck("domain").uniq & Huayu::TaiwanEverydayImporter::DOMAINS
    areas.map { |area| connection("everyday", t("everyday.scenarios.#{area}"), everyday_path(area:)) }
  end
end
