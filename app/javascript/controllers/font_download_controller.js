import { Controller } from "@hotwired/stimulus";
import { loadFontFile } from "lib/font_file";

export default class extends Controller {
  static targets = ["button", "progress", "status"];
  static values = {
    url: String,
    family: String,
    bytes: Number,
    loading: String,
    failed: String,
    state: { type: String, default: "idle" },
  };

  disconnect() {
    this.aborter?.abort();
  }

  apply(event) {
    if (this.stateValue === "ready") return;

    event.preventDefault();
    if (this.stateValue === "loading") return;

    void this.download();
  }

  async download() {
    this.aborter = new AbortController();
    this.progressTarget.value = 0;
    this.stateValue = "loading";

    try {
      await loadFontFile({
        url: this.urlValue,
        family: this.familyValue,
        bytes: this.bytesValue,
        signal: this.aborter.signal,
        progress: (share) => (this.progressTarget.value = share),
      });
      this.stateValue = "ready";
      this.element.requestSubmit();
    } catch (error) {
      if (error.name !== "AbortError") this.stateValue = "failed";
    }
  }

  stateValueChanged(state) {
    this.buttonTarget.disabled = state === "loading";
    this.progressTarget.hidden = state !== "loading";
    this.statusTarget.textContent =
      { loading: this.loadingValue, failed: this.failedValue }[state] || "";
  }
}
