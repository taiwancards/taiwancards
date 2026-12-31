import { Controller } from "@hotwired/stimulus";
import { loadFontFile } from "lib/font_file";

const ROOMY = "(min-width: 64rem)";

export default class extends Controller {
  static targets = ["text", "script", "note", "progress", "status"];
  static values = { failed: String };

  connect() {
    this.aborter = new AbortController();
    const first = this.scriptTargets.find(
      (script) => script.dataset.first === "true",
    );
    if (first && this.affordable(first)) void this.show(first);
  }

  disconnect() {
    this.aborter.abort();
  }

  choose(event) {
    void this.show(event.currentTarget);
  }

  affordable(script) {
    if (!script.dataset.url) return true;
    return window.matchMedia(ROOMY).matches && !navigator.connection?.saveData;
  }

  async show(script) {
    this.asked = script;
    this.statusTarget.textContent = "";
    try {
      await this.load(script);
    } catch (error) {
      if (error.name !== "AbortError" && this.asked === script)
        this.statusTarget.textContent = this.failedValue;
      return;
    }
    if (this.asked === script) this.apply(script);
  }

  async load(script) {
    const { url, family, bytes } = script.dataset;
    if (!url || script.dataset.ready) return;

    this.progressTarget.hidden = false;
    this.progressTarget.value = 0;
    try {
      await loadFontFile({
        url,
        family,
        bytes: Number(bytes),
        signal: this.aborter.signal,
        progress: (share) => {
          this.progressTarget.value = share;
        },
      });
      script.dataset.ready = "true";
    } finally {
      this.progressTarget.hidden = true;
    }
  }

  apply(chosen) {
    const { family, script } = chosen.dataset;
    this.textTarget.style.fontFamily = family
      ? `"${family}", var(--font-hanzi)`
      : "";
    this.scriptTargets.forEach((button) => {
      button.setAttribute("aria-pressed", String(button === chosen));
    });
    this.noteTargets.forEach((note) => {
      note.hidden = note.dataset.script !== script;
    });
  }
}
