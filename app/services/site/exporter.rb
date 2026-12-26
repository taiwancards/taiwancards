# frozen_string_literal: true

require "action_dispatch/testing/integration"

module Site
  class Exporter
    PAGES = {
      "/" => ".",
      "/licenses" => "licenses",
      "/privacy" => "privacy",
      "/terms" => "terms"
    }.freeze

    STAYS_HERE = PAGES.keys.to_set

    LEGACY = %w[licenses privacy terms].freeze

    REQUIRED = %w[SITE_URL APP_URL ASSETS_BASE_URL].freeze

    ASSET_LINKS = ".well-known/assetlinks.json"

    SHORT_LINKS = Research::Copy::EDITIONS
      .to_h { |edition, copy|
        [
          "research_#{edition}",
          {path: "/research_#{edition}", lang: copy["lang"], title: copy["title"], label: copy["short_link_label"]}
        ]
      }
      .freeze

    def initialize(root: Rails.root.join("site"), io: $stdout)
      @root = Pathname(root)
      @io = io
      @assets = Set.new
    end

    def call
      missing = REQUIRED.reject { |name| ENV[name].present? }
      raise "site:build needs #{missing.join(", ")} in .env — see .env.dev" if missing.any?

      Site.while_exporting do
        prepare
        I18n.available_locales.each { |locale| PAGES.each_key { |path| write(path, locale) } }
        copy_assets
        copy_public
        write_asset_links
        write_sitemap
        write_root_fallback
        write_legacy_copies
        write_short_links
        report
      end
    end

    private

    def prepare
      @root.rmtree if @root.exist?
      @root.mkpath
    end

    def write(path, locale)
      html = rewrite(fetch(path, locale), locale, path)
      target = destination(path, locale)
      target.dirname.mkpath
      target.write(html)
    end

    def destination(path, locale)
      folder = PAGES.fetch(path)
      prefix = @root.join(locale.to_s)
      folder == "." ? prefix.join("index.html") : prefix.join(folder, "index.html")
    end

    def fetch(path, locale)
      session = ActionDispatch::Integration::Session.new(Rails.application)
      session.host = "localhost"
      session.get("/#{locale}#{path}".chomp("/"), headers: {"HTTP_COOKIE" => "locale=#{locale}"})

      raise "#{path} for #{locale} answered #{session.response.status}" unless session.response.successful?

      session.response.body
    end

    def rewrite(html, locale, path)
      html = strip_dynamic(html)
      html = collect_and_keep_assets(html)
      html = refuse_server_forms(html, path)
      html = absolutize_links(html, locale)
      html = absolutize_forms(html)
      html = canonicalise(html, locale, path)
      scripts = path == "/" ? [behavior, motion] : [behavior]
      html.sub("</head>") { "#{scripts.join("\n")}\n</head>" }
    end

    def refuse_server_forms(html, path)
      return html unless html.include?("method=\"post\"")

      raise "#{path} still renders a form that only a server can answer"
    end

    def canonicalise(html, locale, path)
      here = "#{site_url}#{local(path, locale)}"

      html = html.gsub(%r{https?://localhost(:\d+)?/?}, "#{site_url}/")
      html = html.gsub(/<link[^>]*rel="canonical"[^>]*>/) do |tag|
        tag.sub(/href="[^"]*"/, "href=\"#{here}\"")
      end

      html = html.gsub(/<meta[^>]*property="og:url"[^>]*>/) do |tag|
        tag.sub(/content="[^"]*"/, "content=\"#{here}\"")
      end

      html.sub("</head>", "#{alternates(path)}\n#{hints}\n</head>")
    end

    def hints
      core = FontAssets.kai_core_url
      lines = []
      lines << "<link rel=\"preload\" as=\"font\" type=\"font/woff2\" crossorigin href=\"#{core}\">" if core

      [FontAssets.base_url, app_url].compact.uniq.each do |origin|
        lines.unshift("<link rel=\"preconnect\" href=\"#{origin}\" crossorigin>")
      end

      lines.join("\n")
    end

    def alternates(path)
      tags = I18n.available_locales.map do |other|
        "<link rel=\"alternate\" hreflang=\"#{other}\" href=\"#{site_url}#{local(path, other)}\">"
      end

      tags <<
        "<link rel=\"alternate\" hreflang=\"x-default\" " \
          "href=\"#{site_url}#{local(path, I18n.default_locale)}\">"
      tags.join("\n")
    end

    def app_url = @app_url ||= ENV.fetch("APP_URL").chomp("/")

    def site_url = @site_url ||= ENV.fetch("SITE_URL").chomp("/")

    def strip_dynamic(html)
      html
        .gsub(/ nonce="[^"]*"/, "")
        .gsub(/<meta name="csrf-(param|token)"[^>]*>\n?/, "")
        .gsub(/<meta name="csp-nonce"[^>]*>\n?/, "")
        .gsub(%r{<script type="importmap".*?</script>\n?}m, "")
        .gsub(/<link rel="modulepreload"[^>]*>\n?/, "")
        .gsub(%r{<script type="module">.*?</script>\n?}m, "")
        .gsub(/<link[^>]*rel="manifest"[^>]*>\n?/, "")
        .gsub(/<link[^>]*rel="alternate"[^>]*>\n?/, "")
    end

    def collect_and_keep_assets(html)
      html.gsub(%r{(?:href|src)="(/assets/[^"]+)"}) do |match|
        @assets << Regexp.last_match(1)
        match
      end
    end

    def absolutize_links(html, locale)
      html.gsub(%r{href="(/[^"#][^"]*|/)"}) do
        path = Regexp.last_match(1)
        bare = Locales.strip(path)
        href = if STAYS_HERE.include?(bare)
          local(bare, Locales.prefix(path) || locale)
        elsif path.start_with?("/assets/", "/icon", "/favicon", "/apple-touch-icon", "/manifest")
          path
        else
          "#{app_url}#{path}"
        end

        "href=\"#{href}\""
      end
    end

    def absolutize_forms(html)
      html.gsub(%r{action="(/[^"]*)"}) { "action=\"#{app_url}#{Regexp.last_match(1)}\"" }
    end

    def local(path, locale)
      path == "/" ? "/#{locale}/" : "/#{locale}#{path}"
    end

    def behavior
      <<~HTML
        <script>
        (function () {
          var hookLink = function (field) {
            var hook = field.closest("[data-controller~='name-hook']");
            var link = hook && hook.querySelector("[data-name-hook-target=link]");
            if (!link) return null;
            var base = link.href.split("#")[0];
            var name = field.value.trim();
            link.href = name ? base + "#name=" + encodeURIComponent(name) : base;
            return link;
          };

          document.addEventListener("input", function (event) {
            if (event.target.matches("[data-name-hook-target=name]")) hookLink(event.target);
          });

          document.addEventListener("keydown", function (event) {
            if (event.key === "Enter" && !event.isComposing && event.target.matches("[data-name-hook-target=name]")) {
              event.preventDefault();
              var link = hookLink(event.target);
              if (link) link.click();
              return;
            }
            if (event.key !== "Escape") return;
            document.querySelectorAll("[data-menu-target=panel]").forEach(function (panel) {
              panel.classList.add("hidden");
            });
          });

          document.addEventListener("click", function (event) {
            var hooked = event.target.closest("[data-name-hook-target=link]");
            var field = hooked && hooked.closest("[data-controller~='name-hook']").querySelector("[data-name-hook-target=name]");
            if (field) hookLink(field);

            var opener = event.target.closest("[data-action~='menu#toggle']");
            var panels = document.querySelectorAll("[data-menu-target=panel]");
            var wanted = opener && opener.parentElement.querySelector("[data-menu-target=panel]");
            var opening = wanted && wanted.classList.contains("hidden");
            panels.forEach(function (panel) { panel.classList.add("hidden"); });
            if (opening) wanted.classList.remove("hidden");

            var language = event.target.closest("[data-controller~='language-memory']");
            if (language) {
              try { localStorage.setItem("site_locale", language.dataset.languageMemoryCodeValue); } catch (error) {}
            }
          });

          if (navigator.sendBeacon) {
            var view = JSON.stringify({ path: location.pathname, referrer: document.referrer, site: true });
            navigator.sendBeacon("#{app_url}/hit", new Blob([view], { type: "text/plain" }));
          }
        })();
        </script>
      HTML
    end

    MOTION = Rails.root.join("app/javascript/lib/landing_motion.js")
    private_constant :MOTION

    def motion
      <<~HTML
        <script>
        (function () {
        #{MOTION.read.sub(/^export /, "").strip}

        var start = function () { startLandingMotion(document); };
        document.readyState === "loading" ? document.addEventListener("DOMContentLoaded", start) : start();
        })();
        </script>
      HTML
    end

    def copy_assets
      by_digest = Rails.application.assets.load_path.assets.index_by { |asset| asset.digested_path.to_s }

      @assets.each do |path|
        asset = by_digest[path.delete_prefix("/assets/")]
        raise "#{path} is referenced but Propshaft does not know it" if asset.nil?

        target = @root.join(path.delete_prefix("/"))
        target.dirname.mkpath
        target.binwrite(asset.compiled_content)
      end
    end

    PUBLIC_FILES = %w[favicon.ico icon.svg apple-touch-icon.png og.png robots.txt].freeze
    private_constant :PUBLIC_FILES

    def copy_public
      PUBLIC_FILES.each do |name|
        source = Rails.public_path.join(name)
        FileUtils.cp(source, @root.join(name)) if source.exist?
      end

      copy_fonts
    end

    def copy_fonts
      from_css = @root.glob("assets/*.css").flat_map { |css| css.read.scan(%r{url\("/fonts/([^"]+)"\)}).flatten }
      from_html = @root.glob("**/*.html").flat_map { |page| page.read.scan(%r{"/fonts/([^"]+)"}).flatten }
      wanted = (from_css + from_html).uniq
      return if wanted.empty?

      target = @root.join("fonts")
      target.mkpath
      wanted.each do |name|
        source = FontAssets.directory.join(name)
        raise "#{name} is referenced by the stylesheets but missing from #{FontAssets.directory}" unless source.exist?

        FileUtils.cp(source, target.join(name))
      end
    end

    def write_asset_links
      return unless AndroidApp.configured?

      target = @root.join(ASSET_LINKS)
      target.dirname.mkpath
      target.write(AndroidApp.asset_links.to_json)
    end

    def write_root_fallback
      @root.join("index.html").write(
        <<~HTML
          <!doctype html>
          <html lang="en">
          <head>
          <meta charset="utf-8">
          <title>#{I18n.t("app.name")}</title>
          <link rel="canonical" href="#{site_url}/#{I18n.default_locale}/">
          #{alternates("/")}
          <noscript><meta http-equiv="refresh" content="0; url=/#{I18n.default_locale}/"></noscript>
          <script>
          (function () {
            var fallback = "#{I18n.default_locale}";
            var known = #{I18n.available_locales.map(&:to_s).to_json};
            var countries = #{Locales::COUNTRIES.to_json};
            var vetoes = #{Locales::COUNTRY_VETOES.to_json};
            var legacy = #{Locales::LEGACY.to_json};
            var go = function (code) { location.replace("/" + code + "/"); };
            var stored = null;
            try { stored = localStorage.getItem("site_locale"); } catch (error) {}
            if (known.indexOf(stored) !== -1) return go(stored);

            var spoken = (navigator.languages || [navigator.language || ""])
              .map(function (tag) { var code = tag.split("-")[0].toLowerCase(); return legacy[code] || code; });
            var said = spoken.filter(function (code) { return known.indexOf(code) !== -1; })[0];
            if (said && said !== fallback) return go(said);

            var done = false;
            var settle = function (country) {
              if (done) return;
              done = true;
              var vetoed = (vetoes[country] || []).some(function (code) { return spoken.indexOf(code) !== -1; });
              go((!vetoed && countries[country]) || said || fallback);
            };
            setTimeout(settle, 800);
            fetch("/cdn-cgi/trace")
              .then(function (response) { return response.text(); })
              .then(function (text) { settle((text.match(/^loc=(.+)$/m) || [])[1]); })
              .catch(function () { settle(); });
          })();
          </script>
          </head>
          <body><a href="/#{I18n.default_locale}/">#{I18n.t("app.name")}</a></body>
          </html>
        HTML
      )
    end

    def write_legacy_copies
      LEGACY.each do |folder|
        target = @root.join(folder, "index.html")
        target.dirname.mkpath
        target.write(@root.join(I18n.default_locale.to_s, folder, "index.html").read)
      end
    end

    def write_short_links
      SHORT_LINKS.each do |folder, link|
        target = @root.join(folder, "index.html")
        target.dirname.mkpath
        target.write(short_link(**link))
      end
    end

    def short_link(path:, lang:, title:, label:)
      url = "#{app_url}#{path}"
      <<~HTML
        <!doctype html>
        <html lang="#{lang}">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <meta name="robots" content="noindex">
        <title>#{ERB::Util.html_escape(title)}</title>
        <link rel="canonical" href="#{url}">
        <meta http-equiv="refresh" content="0; url=#{url}">
        <script>location.replace(#{url.to_json});</script>
        </head>
        <body><p><a href="#{url}">#{ERB::Util.html_escape(label)}</a></p></body>
        </html>
      HTML
    end

    def write_sitemap
      entries = PAGES.keys.flat_map { |path| I18n.available_locales.map { |locale| [path, locale] } }

      @root.join("sitemap.xml").write(
        <<~XML
          <?xml version="1.0" encoding="UTF-8"?>
          <urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">
          #{entries.map { |path, locale| url_entry(path, locale) }.join("\n")}
          </urlset>
        XML
      )

      robots = @root.join("robots.txt")
      robots.write("#{robots.read.chomp if robots.exist?}\nSitemap: #{site_url}/sitemap.xml\n")
    end

    def url_entry(path, locale)
      links = alternate_links(path).map { |line| "    #{line}" }
      ["  <url>", "    <loc>#{site_url}#{local(path, locale)}</loc>", *links, "  </url>"].join("\n")
    end

    def alternate_links(path)
      I18n.available_locales.map do |other|
        "<xhtml:link rel=\"alternate\" hreflang=\"#{other}\" href=\"#{site_url}#{local(path, other)}\"/>"
      end
    end

    def report
      files = Site.files(@root)
      @io.puts(format("site: %d files, %.1f KB in %s", files.length, files.sum(&:size) / 1024.0, @root))
      files.sort.each { |file| @io.puts("  #{file.relative_path_from(@root)}") }
      files
    end
  end
end
