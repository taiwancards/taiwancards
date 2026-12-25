# frozen_string_literal: true

require "io/nonblock"

module Print
  class HeadlessShell
    class Failed < StandardError
    end

    BINARY = "~/Library/Caches/ms-playwright/chromium_headless_shell-*/chrome-headless-shell-*/chrome-headless-shell"
    FLAGS = %w[--headless --remote-debugging-pipe --mute-audio --no-first-run --no-default-browser-check].freeze
    BREAK = "\0"
    WAIT = 120

    def self.binary
      chosen = ENV["HEADLESS_SHELL"].presence || Dir.glob(File.expand_path(BINARY)).max
      raise Failed, "no headless shell found, name one in HEADLESS_SHELL" unless chosen && File.executable?(chosen)

      chosen
    end

    def self.open
      shell = new
      yield(shell)
    ensure
      shell&.close
    end

    def initialize(binary: self.class.binary)
      @profile = Dir.mktmpdir("headless-shell")
      to_shell, @feed = IO.pipe(binmode: true)
      @collect, from_shell = IO.pipe(binmode: true)
      [to_shell, from_shell].each { |pipe| pipe.nonblock = false }
      @pid = Process.spawn(
        binary,
        *FLAGS,
        "--user-data-dir=#{@profile}",
        3 => to_shell,
        4 => from_shell,
        :out => File::NULL,
        :err => File::NULL
      )
      to_shell.close
      from_shell.close
      @serial = 0
      target = command("Target.createTarget", url: "about:blank").fetch("targetId")
      @session = command("Target.attachToTarget", targetId: target, flatten: true).fetch("sessionId")
      command("Page.enable")
    end

    def cookie(name, value, url)
      command("Network.setCookie", name:, value:, url:)
    end

    def visit(url)
      answer = command("Page.navigate", url:)
      raise Failed, "#{url}: #{answer["errorText"]}" if answer["errorText"]

      wait_for("Page.loadEventFired")
    end

    def evaluate(script)
      answer = command("Runtime.evaluate", expression: script, awaitPromise: true, returnByValue: true)
      raise Failed, answer.dig("exceptionDetails", "exception", "description") if answer["exceptionDetails"]

      answer.dig("result", "value")
    end

    def command(method, **params)
      id = @serial += 1
      message = {id:, method:, params:}
      message[:sessionId] = @session if @session
      @feed.write(JSON.generate(message), BREAK)
      @feed.flush
      answer = read_until { |event| event["id"] == id }
      raise Failed, "#{method}: #{answer.dig("error", "message")}" if answer["error"]

      answer.fetch("result")
    end

    def close
      [@feed, @collect].each { |pipe| pipe.close unless pipe.closed? }
      suppress(Errno::ESRCH) { Process.kill("TERM", @pid) }
      suppress(Errno::ECHILD) { Process.wait(@pid) }
      FileUtils.rm_rf(@profile)
    end

    private

    def wait_for(method) = read_until { |event| event["method"] == method }

    def read_until
      Timeout.timeout(WAIT, Failed, "the headless shell did not answer in #{WAIT} s") do
        loop do
          line = @collect.gets(BREAK) || raise(Failed, "the headless shell stopped")
          event = JSON.parse(line.chomp(BREAK))
          return event if yield(event)
        end
      end
    end
  end
end
