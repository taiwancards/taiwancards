import { Controller } from "@hotwired/stimulus";
import { load, PASS, recordDone, strength } from "lib/cangjie_progress";

export default class extends Controller {
  static targets = ["bench", "band", "count"];
  static values = { top: Array, size: Number, slug: String };

  connect() {
    this.paint();
  }

  band(at) {
    return this.topValue.slice(at * this.sizeValue, (at + 1) * this.sizeValue);
  }

  start(event) {
    this.current = Number(event.currentTarget.dataset.band);
    const state = load();
    const tasks = this.band(this.current)
      .map((char, order) => ({ char, order, strength: strength(char, state) }))
      .sort((a, b) => a.strength - b.strength || a.order - b.order)
      .map(({ char }) => ({ kind: "type", char }));

    this.paint();
    this.benchTarget.hidden = false;
    this.dispatch("open", {
      target: this.benchTarget,
      bubbles: false,
      detail: { tasks },
    });
  }

  finish() {
    this.paint();
    if (this.typed(this.topValue) / this.topValue.length >= PASS)
      recordDone(this.slugValue);
  }

  typed(chars, state = load()) {
    return chars.filter((char) => state.chars[char]?.right > 0).length;
  }

  paint() {
    const state = load();
    this.bandTargets.forEach((button, at) => {
      const chars = this.band(at);
      this.countTargets[at].textContent =
        `${this.typed(chars, state)} / ${chars.length}`;
      button.setAttribute("aria-pressed", String(at === this.current));
    });
  }
}
