# frozen_string_literal: true

require "rails_helper"
require "open3"

RSpec.describe "The service worker" do
  let(:worker) { Rails.root.join("app/javascript/service_worker.js").to_s }
  let(:bun) {
    ENV.fetch("PATH").split(File::PATH_SEPARATOR).map { |dir| File.join(dir, "bun") }.find { |path|
      File.executable?(path)
    }
  }
  let(:stage) {
    <<~JS
      const listeners = {};
      const stored = (body) => ({ json: async () => body, text: async () => body });
      const kept = {
        "/__shell/en/page": stored("<html>§MAIN§"),
        "/__frag/en/dict/a": stored({ t: "a", m: "copy" }),
        "/__frag/en/offline": stored({ t: "home", m: "home" }),
      };
      globalThis.self = { addEventListener: (name, run) => (listeners[name] = run), location: { origin: "https://x.test" }, navigator: {} };
      globalThis.caches = { open: async () => ({ match: async (key) => kept[key] }) };
      Object.defineProperty(globalThis, "navigator", { value: { onLine: true } });
      const wait = globalThis.setTimeout;
      const waits = [];
      globalThis.setTimeout = (run, ms) => { waits.push(ms); return wait(run, 20); };
      const late = (ms) => new Promise((resolve) => wait(() => resolve(new Response("live")), ms));
      new Function(await Bun.file(process.env.WORKER).text())();
      const ask = async (path, network, headers = {}) => {
        globalThis.fetch = network;
        let answer;
        const request = { method: "GET", mode: "navigate", url: `https://x.test${path}`, headers: new Headers(headers) };
        listeners.fetch({ request, respondWith: (promise) => (answer = promise) });
        return (await answer).text();
      };
    JS
  }

  def evaluate(expression)
    skip("bun is not installed") unless bun
    output, status = Open3.capture2e({"WORKER" => worker}, bun, "--eval", "#{stage}\nconsole.log(await #{expression});")
    raise output unless status.success?

    output.lines.last.strip
  end

  it "shows the live page when the network answers in time" do
    expect(evaluate("ask('/en/dict/a', () => late(0))")).to(eq("live"))
  end

  it "shows the stored copy when the network stays silent" do
    expect(evaluate("ask('/en/dict/a', () => new Promise(() => {}))")).to(include("copy"))
  end

  it "does not wait again for a network that has just been silent, until it answers" do
    pages = "[() => new Promise(() => {}), () => new Promise(() => {}), () => late(5), () => late(0)]"
    asked = "(async () => { for (const network of #{pages}) await ask(network.toString().includes('late') ? " \
      "'/en/dict/b' : '/en/dict/a', network); return JSON.stringify(waits); })()"

    expect(JSON.parse(evaluate(asked))).to(eq([4000, 0, 0, 4000]))
  end

  it "keeps waiting for the network when there is no copy of the page" do
    expect(evaluate("ask('/en/dict/b', () => late(80))")).to(eq("live"))
  end

  it "never puts a whole page in place of a slow frame" do
    expect(evaluate("ask('/en/dict/a', () => late(80), { 'Turbo-Frame': 'words' })")).to(eq("live"))
  end

  it "opens the offline home when the network fails and there is no copy" do
    expect(evaluate("ask('/en/dict/b', async () => { throw new Error('down') })")).to(include("home"))
  end
end
