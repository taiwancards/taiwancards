# frozen_string_literal: true

require "rails_helper"

RSpec.describe ChangelogHelper do
  let(:routed) do
    Rails
      .application
      .routes
      .routes
      .filter_map { |route|
        controller, action = route.defaults.values_at(:controller, :action)
        [controller, action] if controller && action
      }
      .uniq
  end

  def quiet?(controller, action)
    allow(helper).to(receive_messages(controller_path: controller, action_name: action))
    helper.changelog_quiet_here?
  end

  it "names only areas that exist" do
    stale = ChangelogHelper::QUIET_AREAS.reject do |area|
      controller, action = area.split("#")
      routed.any? { |pair| pair.first == controller && (action.nil? || pair.last == action) }
    end

    expect(stale).to(be_empty)
  end

  it "keeps quiet in a whole area or in a single action of one" do
    expect(quiet?("study_sessions", "show")).to(be(true))
    expect(quiet?("pronunciation", "show")).to(be(true))
    expect(quiet?("tocfl", "exam")).to(be(true))
    expect(quiet?("course", "exam")).to(be(true))
    expect(quiet?("admin/changelog_releases", "preview")).to(be(true))
  end

  it "speaks everywhere else" do
    expect(quiet?("tocfl", "index")).to(be(false))
    expect(quiet?("course", "show")).to(be(false))
    expect(quiet?("practice", "index")).to(be(false))
    expect(quiet?("dict", "show")).to(be(false))
  end

  it "keeps a spaced dash on the line before it, so no line starts with a dash" do
    expect(helper.changelog_line("слово — пять навыков")).to(
      eq("слово\u00A0— пять навыков")
    )
    expect(helper.changelog_line("ein Schild – für einen Stapel")).to(eq("ein Schild\u00A0– für einen Stapel"))
    expect(helper.changelog_line("3–5 minutes")).to(eq("3–5 minutes"))
  end

  describe "item links" do
    def line(text, locale: "ru", link: nil) = I18n.with_locale(locale) { helper.changelog_line(text, link:) }

    it "links a site page in the interface language and keeps the rest as text" do
      expect(line("[Учебник](/course): 137 уроков")).to(
        eq("<a class=\"#{ChangelogHelper::ITEM_LINK}\" href=\"/ru/course\">Учебник</a>: 137 уроков")
      )
      expect(line("[コース](/course)：全137課", locale: "ja")).to(
        include("href=\"/ja/course\">コース</a>：全137課")
      )
    end

    it "leaves a path that already names a language as it is" do
      expect(line("[Course](/en/course)")).to(include("href=\"/en/course\""))
    end

    it "prints external, protocol-relative and script targets as typed" do
      {
        "[Site](https://example.com)" => "[Site](https://example.com)",
        "[Host](//example.com)" => "[Host](//example.com)",
        "[Go](javascript:alert(1))" => "[Go](javascript:alert(1))"
      }.each do |typed, shown|
        expect(line(typed)).to(eq(shown))
        expect(line(typed)).not_to(include("<a"))
      end
    end

    it "escapes markup in the text and the path" do
      html = line("<b>x</b> [<i>Курс</i>](/course?a=\"b\"&c=<d>) <script>")

      expect(html).to(include("&lt;b&gt;x&lt;/b&gt; ", "\">&lt;i&gt;Курс&lt;/i&gt;</a> &lt;script&gt;"))
      expect(html).to(include("href=\"/ru/course?a=&quot;b&quot;&amp;c=&lt;d&gt;\""))
      expect(html.scan("<").size).to(eq(2))
    end

    it "links two pages in one line" do
      html = line("[Курс](/course) и [Грамматика](/grammar)")

      expect(html.scan("<a ").size).to(eq(2))
      expect(html).to(
        include("href=\"/ru/course\">Курс</a> и <a", "href=\"/ru/grammar\">Грамматика</a>")
      )
    end

    it "keeps a spaced dash on the line before it, inside and after a link" do
      expect(line("[Курс](/course) — уроки")).to(end_with("</a>\u00A0— уроки"))
      expect(line("[Курс — уроки](/course)")).to(include(">Курс\u00A0— уроки</a>"))
    end

    it "carries the dialog's action on the link" do
      expect(line("[Курс](/course)", link: {action: "changelog#dismiss"})).to(
        include("data-action=\"changelog#dismiss\"")
      )
    end

    it "shows only the link's text where an item is plain text" do
      expect(helper.changelog_plain("[Учебник](/course) — 137 уроков")).to(
        eq("Учебник\u00A0— 137 уроков")
      )
    end
  end

  it "writes the version line with a natural date in every interface language" do
    release = build(:changelog_release, version: "5.0", released_on: Date.new(2026, 12, 1))
    expected = {
      "en" => "December 1, 2026",
      "ru" => "1 декабря 2026",
      "de" => "1. Dezember 2026",
      "vi" => "ngày 1 tháng 12 năm 2026",
      "id" => "1 Desember 2026",
      "ja" => "2026年12月1日"
    }

    expected.each do |code, date|
      line = I18n.with_locale(code) { helper.changelog_dateline(release) }

      expect(line).to(
        include(
          I18n.t("changelog.version", version: "5.0", locale: code),
          "<time datetime=\"2026-12-01\" class=\"font-normal text-muted-foreground\">#{date}</time>"
        )
      )
    end
  end
end
