# frozen_string_literal: true

module RelatedHelper
  RELATED = {
    "laws" => %w[naturalization notices everyday/admin medicine map],
    "laws/work" => %w[notices/work everyday/work laws/residence naturalization],
    "laws/housing" => %w[notices/home everyday/housing laws/money map],
    "laws/residence" => %w[naturalization notices/residence everyday/admin laws/work],
    "laws/rights" => %w[everyday/civics laws/street laws/family naturalization],
    "laws/street" => %w[metro everyday/transport notices/transport map],
    "laws/family" => %w[medicine notices/health everyday/people everyday/lgbt],
    "laws/money" => %w[notices/money everyday/money everyday/payments laws/housing],
    "naturalization" => %w[laws/residence notices/residence culture calendar],
    "notices" => %w[laws everyday phrases medicine],
    "notices/health" => %w[medicine laws/family everyday/health phrases],
    "notices/work" => %w[laws/work everyday/work phrases],
    "notices/money" => %w[laws/money everyday/money everyday/payments],
    "notices/home" => %w[laws/housing everyday/housing everyday/life],
    "notices/transport" => %w[metro map laws/street everyday/transport],
    "notices/residence" => %w[laws/residence naturalization everyday/admin],
    "notices/shops" => %w[laws/money everyday/food everyday/payments],
    "notices/building" => %w[laws/housing everyday/housing everyday/life],
    "notices/school" => %w[everyday/people calendar phrases],
    "everyday" => %w[phrases notices laws culture festivals map],
    "everyday/drinks" => %w[everyday/food phrases culture],
    "everyday/food" => %w[everyday/drinks everyday/breakfast everyday/produce phrases],
    "everyday/breakfast" => %w[everyday/food everyday/drinks phrases],
    "everyday/produce" => %w[everyday/food everyday/payments phrases],
    "everyday/life" => %w[everyday/housing notices/home phrases],
    "everyday/health" => %w[medicine notices/health laws/family],
    "everyday/money" => %w[notices/money laws/money everyday/payments],
    "everyday/payments" => %w[everyday/money notices/money laws/money],
    "everyday/housing" => %w[laws/housing notices/home map],
    "everyday/admin" => %w[laws/residence notices/residence naturalization],
    "everyday/work" => %w[laws/work notices/work phrases],
    "everyday/transport" => %w[metro map laws/street notices/transport],
    "everyday/places" => %w[map metro festivals],
    "everyday/nature" => %w[map everyday/travel calendar],
    "everyday/travel" => %w[map festivals metro everyday/places],
    "everyday/leisure" => %w[games festivals map],
    "everyday/people" => %w[names laws/family culture],
    "everyday/slang" => %w[phrases games everyday/people],
    "everyday/civics" => %w[laws/rights naturalization culture],
    "everyday/faith" => %w[festivals calendar culture map],
    "everyday/intimacy" => %w[laws/family everyday/lgbt medicine],
    "everyday/lgbt" => %w[laws/family everyday/intimacy culture],
    "age" => %w[everyday/people everyday/health everyday/lgbt phrases],
    "calendar" => %w[festivals culture map everyday/faith],
    "festivals" => %w[calendar map everyday/faith culture],
    "metro" => %w[map everyday/transport laws/street everyday/places],
    "map" => %w[metro festivals everyday/places everyday/travel],
    "medicine" => %w[notices/health laws/family everyday/health phrases],
    "culture" => %w[graded/taiwan festivals calendar everyday naturalization],
    "graded/taiwan" => %w[culture map festivals calendar],
    "graded/zhuyin" => %w[phrases everyday],
    "wenyan" => %w[notices laws culture festivals],
    "wenyan/living" => %w[notices laws notices/school everyday/admin],
    "phrases" => %w[everyday notices medicine games],
    "games" => %w[everyday/leisure everyday/slang phrases culture]
  }.freeze

  Related = Data.define(:label, :lede, :path)

  def related_links(key) = RELATED.fetch(key, []).map { |target| related_link(target) }

  private

  def related_link(target)
    section, part = target.split("/")
    if part.nil?
      return Related.new(
        label: t("nav.#{section}"),
        lede: nav_item_lede(related_path(section)),
        path: related_path(section)
      )
    end

    case section
    when "laws"
      Related.new(
        label: "#{t("nav.laws")} · #{t("laws.topics.#{part}.name")}",
        lede: t("laws.topics.#{part}.lede"),
        path: law_topic_path(topic: part)
      )
    when "notices"
      Related.new(
        label: "#{t("nav.notices")} · #{t("notices.situations.#{part}.name")}",
        lede: t("notices.situations.#{part}.lede"),
        path: notices_situation_path(situation: part)
      )
    when "graded"
      Related.new(
        label: t("graded.series.#{part}.title"),
        lede: t("graded.series.#{part}.lede"),
        path: graded_series_path(level: part)
      )
    when "everyday"
      Related.new(
        label: "#{t("nav.everyday")} · #{t("everyday.scenarios.#{part}")}",
        lede: nil,
        path: everyday_path(area: part)
      )
    end
  end

  def related_path(section) = public_send(:"#{section}_path")
end
