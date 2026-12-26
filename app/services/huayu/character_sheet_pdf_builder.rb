# frozen_string_literal: true

require "open3"
require "open-uri"

module Huayu
  class CharacterSheetPdfBuilder
    class Refused < StandardError
    end

    Sheet = Data.define(:level, :locale, :variant) do
      def path = "/#{locale}/tbcl/#{level}/characters?all=1"

      def name = "TaiwanCards_TBCL#{level}_#{variant}_#{locale}.pdf"

      def keys = [level.to_s, locale.to_s, variant]

      def to_s = "level #{level} #{locale} #{variant}"
    end

    PAPER = {width: 1047, height: 733, deviceScaleFactor: 1, mobile: false}.freeze
    PRINT = {preferCSSPageSize: true, printBackground: true, generateTaggedPDF: true}.freeze
    MARK = "TaiwanCards · taiwancards.app"
    FAMILIES = /Roboto|TaipeiSansTC|TW-Kai|NotoSans(TC|JP)/
    STYLES = %w[
      app/assets/tailwind/character_sheet.css
      app/assets/tailwind/print_mark.css
      app/assets/stylesheets/fonts.css
      app/assets/stylesheets/kai_faces.css
      vendor/assets/stylesheets/sans_faces.css
      vendor/assets/stylesheets/noto_faces.css
    ]
      .freeze
    SOURCE = [".char-sheet > header", ".sheet-table", ".print-mark"].freeze
    JAPANESE_FONT = "https://github.com/google/fonts/raw/main/ofl/notosansjp/NotoSansJP%5Bwght%5D.ttf"
    SETTLED = <<~JS
      (async () => {
        const until = async (ready) => { while (!ready()) await new Promise((done) => setTimeout(done, 20)); };
        await until(() => document.querySelector(".char-sheet")?.dataset.ready === "true");
        await document.fonts.ready;
        await new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done)));
        await document.fonts.ready;
      })()
    JS
    PROBLEMS = <<~JS
      (() => {
        const failed = [...document.fonts].filter((face) => face.status === "error" && !face.family.includes("Han TC"));
        const wide = [...document.querySelectorAll(".sheet-table :is(td, th)")].filter((cell) => cell.scrollWidth > cell.clientWidth + 1);
        const table = document.querySelector(".sheet-table");
        const unpaired = [...document.querySelectorAll("[data-unpaired]")];
        return [
          ...unpaired.map((word) => `the zhuyin and pinyin of ${word.dataset.unpaired} do not pair: ${word.textContent}`),
          ...failed.map((face) => `font ${face.family} ${face.unicodeRange} did not load`),
          ...wide.slice(0, 5).map((cell) => `"${cell.innerText.slice(0, 40)}" overflows its cell`),
          ...(table.offsetWidth > document.documentElement.clientWidth + 1 ? ["the table is wider than the page"] : []),
          ...(document.documentElement.lang ? [] : ["no language on the document"]),
        ];
      })()
    JS

    def initialize(
      levels: CharacterSheet.levels,
      locales: Locales::ALL,
      directory: SharedAssets.directory(CharacterSheetPdfs::MOUNT),
      manifest: AppData.target_path(CharacterSheetPdfs::MANIFEST),
      workers: 4,
      force: false,
      io: $stdout
    )
      @sheets = levels.product(locales, CharacterSheetPdfs::VARIANTS).map { |level, locale, variant|
        Sheet.new(level:, locale:, variant:)
      }
      @directory = Pathname(directory)
      @manifest = Pathname(manifest)
      @workers = workers
      @force = force
      @io = io
      @lock = Mutex.new
    end

    def call
      rows = read
      Print::LocalServer.open do |server|
        spread do |shell, sheet|
          row = build(server.url, shell, sheet, rows.dig(*sheet.keys))
          @lock.synchronize { record(rows, sheet, row) }
        end
      end

      ordered(rows)
    ensure
      if rows
        write(ordered(rows))
        sweep(ordered(rows))
        CharacterSheetPdfs::DATA.reset!
      end
    end

    private

    def read = @manifest.exist? ? JSON.parse(@manifest.read) : {}

    def record(rows, sheet, row)
      level, locale, variant = sheet.keys
      rows[level] ||= {}
      (rows[level][locale] ||= {})[variant] = row
    end

    def spread
      queue = Queue.new(@sheets)
      queue.close
      threads = Array.new([@workers, @sheets.size].min) {
        Thread.new do
          Thread.current.report_on_exception = false
          Print::HeadlessShell.open do |shell|
            while (sheet = queue.pop)
              yield(shell, sheet)
            end
          end
        rescue StandardError
          queue.clear
          raise
        end
      }
      threads.each { |thread| suppress(StandardError) { thread.join } }
      threads.each(&:value)
    end

    def build(base, shell, sheet, previous)
      digest = digest_of(base, sheet)
      if !@force && previous && previous["digest"] == digest && @directory.join(previous["file"]).file?
        say("  #{sheet}: unchanged")
        return previous
      end

      pdf = render(base, shell, sheet)
      file = "#{digest[0, 12]}/#{sheet.name}"
      target = @directory.join(file)
      target.dirname.mkpath
      target.binwrite(pdf)
      pages = verified(target, sheet)
      say("  #{sheet}: #{pages} pages, #{(pdf.bytesize / 1024.0).round} KB")
      {"file" => file, "digest" => digest, "pages" => pages, "bytes" => pdf.bytesize}
    end

    def digest_of(base, sheet)
      response = Net::HTTP.get_response(URI("#{base}#{sheet.path}"), {"Cookie" => "#{Authentication::DEV_GUEST}=1"})
      raise Refused, "#{sheet}: the page answered #{response.code}" unless response.code == "200"

      page = Nokogiri::HTML5(response.body.dup.force_encoding(Encoding::UTF_8))
      page.xpath("//comment()").remove
      parts = SOURCE.map { |selector| page.at_css(selector)&.to_html || raise(Refused, "#{sheet}: no #{selector}") }
      ready = page.at_css(".char-sheet")["data-character-sheet-ready-value"]
      Digest::SHA256.hexdigest([page.title, *parts, ready, styles, PRINT.to_json, *sheet.keys].join("\n"))
    end

    def styles
      @styles ||= STYLES.map { |path| Digest::SHA256.file(Rails.root.join(path)).hexdigest }.join
    end

    def render(base, shell, sheet)
      shell.command("Emulation.setEmulatedMedia", media: "print")
      shell.command("Emulation.setDeviceMetricsOverride", **PAPER)
      shell.cookie(Authentication::DEV_GUEST, "1", base)
      shell.cookie(ZhuyinHelper::READINGS_COOKIE, sheet.variant, base)
      shell.visit("#{base}#{sheet.path}")
      shell.evaluate(japanese_face) if sheet.locale.to_s == "ja"
      shell.evaluate(SETTLED)
      problems = shell.evaluate(PROBLEMS)
      raise Refused, "#{sheet}: #{problems.join("; ")}" if problems.any?

      Base64.decode64(shell.command("Page.printToPDF", **PRINT).fetch("data"))
    end

    def japanese_face
      @lock.synchronize {
        @japanese_face ||= <<~JS
          (async () => {
            const face = new FontFace("Noto Sans JP", "url(data:font/ttf;base64,#{Base64.strict_encode64(japanese_font.binread)})", { weight: "100 900" });
            document.fonts.add(await face.load());
            document.querySelector(".char-sheet").style.setProperty("--font-sans", '"Roboto", "Noto Sans JP", "Noto Sans TC"');
          })()
        JS
      }
    end

    def japanese_font
      target = Rails.root.join("tmp/print_fonts/NotoSansJP.ttf")
      return target if target.file?

      target.dirname.mkpath
      target.binwrite(URI.parse(JAPANESE_FONT).open("User-Agent" => FontAssets::USER_AGENT, &:read))
      target
    end

    def verified(file, sheet)
      pages = Nokogiri::HTML5(tool("pdftotext", "-bbox", file, "-")).css("page")
      raise Refused, "#{sheet}: the document has no pages" if pages.empty?

      bare = pages.size.times.reject { |index| marked?(pages[index]) }
      raise Refused, "#{sheet}: no clear \"#{MARK}\" at the foot of page #{bare.map(&:next).join(", ")}" if bare.any?

      foreign = tool("pdffonts", file).lines.drop(2).map { |line| line.split.first }.grep_v(FAMILIES)
      raise Refused, "#{sheet}: fonts of this machine in the document: #{foreign.uniq.join(", ")}" if foreign.any?

      pages.size
    rescue Refused
      FileUtils.rm_rf(file.dirname)
      raise
    end

    def marked?(page)
      words = page.css("word").map { |word| [word.text, word["xmin"].to_f, word["ymin"].to_f, word["ymax"].to_f] }
      *rest, first, second, third = words.sort_by { |_, _, top, _| top }
      foot = [first, second, third].compact.sort_by { |_, left, *| left }
      return false unless foot.map(&:first) == MARK.split

      rest.all? { |_, _, _, bottom| bottom <= foot.map { |word| word[2] }.min }
    end

    def tool(*command)
      output, errors, status = Open3.capture3(*command.map(&:to_s))
      raise Refused, "#{command.first}: #{errors.strip}" unless status.success?

      output.force_encoding(Encoding::UTF_8)
    end

    def ordered(rows)
      CharacterSheet.levels.map(&:to_s).each_with_object({}) do |level, kept|
        locales = rows.fetch(level, {}).slice(*Locales::ALL)
        kept[level] = locales if locales.any?
      end
    end

    def write(rows)
      @manifest.dirname.mkpath
      @manifest.write("#{JSON.pretty_generate(rows)}\n")
    end

    def sweep(rows)
      served = rows.values.flat_map(&:values).flat_map(&:values).to_set { |row| row["file"] }
      @directory.glob("*/*.pdf").each { |file|
        file.delete unless served.include?(file.relative_path_from(@directory).to_s)
      }
      @directory.glob("*").select { |entry| entry.directory? && entry.empty? }.each(&:rmdir)
    end

    def say(line) = @lock.synchronize { @io.puts(line) }
  end
end
