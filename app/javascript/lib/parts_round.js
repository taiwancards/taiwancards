import { Controller } from "@hotwired/stimulus";
import { csrfToken } from "lib/csrf";
import { typingElsewhere } from "lib/hotkeys";

const PAUSE_MS = 1600;
const KEYS = "1234567890";

export default class extends Controller {
  static targets = [
    "round",
    "progress",
    "reading",
    "tile",
    "made",
    "madeChar",
    "madeReading",
    "madeMeaning",
    "note",
    "why",
    "next",
    "done",
    "score",
  ];
  static values = { items: Array, url: String, mode: String, level: Number };

  connect() {
    this.position = -1;
    this.correct = 0;
    this.unsent = { right: 0, total: 0 };
    this.next();
  }

  disconnect() {
    clearTimeout(this.timer);
    this.send();
  }

  next() {
    clearTimeout(this.timer);
    this.position += 1;
    this.item = this.itemsValue[this.position];
    if (!this.item) return this.finish();

    this.state = "asking";
    this.nextTarget.hidden = true;
    this.clearFeedback();
    this.progressTarget.textContent = `${this.position + 1} / ${this.itemsValue.length}`;
    this.ask();
    if (this.position === 0) return;

    this.keepFocus();
    this.roundTarget.scrollIntoView({ block: "nearest" });
  }

  fillTiles(parts) {
    this.tileTargets.forEach((tile, index) => {
      delete tile.dataset.state;
      tile.disabled = false;
      tile.hidden = index >= parts.length;
      tile.textContent = parts[index] ?? "";
    });
  }

  key(event) {
    if (typingElsewhere(event)) return;
    const tile = this.tileTargets[KEYS.indexOf(event.key)];
    if (tile && !tile.hidden && !tile.disabled) this.pick(tile);
  }

  choose(event) {
    this.pick(event.currentTarget);
  }

  disable(tile) {
    const focused = document.activeElement === tile;
    tile.disabled = true;
    if (focused) this.keepFocus();
  }

  keepFocus() {
    const active = document.activeElement;
    const lost = active === document.body || active.disabled || active.hidden;
    if (!lost) return;

    this.tileTargets
      .find((tile) => !tile.hidden && !tile.disabled)
      ?.focus({ preventScroll: true });
  }

  indexOf(tile) {
    return this.tileTargets.indexOf(tile);
  }

  reading(card) {
    const spans = ["zhuyin", "pinyin"].map((kind) => {
      const span = document.createElement("span");
      span.className = kind;
      span.textContent = card[kind] ?? "";
      return span;
    });
    return [spans[0], " ", spans[1]];
  }

  clearFeedback() {
    this.madeTarget.hidden = true;
    this.noteTarget.replaceChildren();
    if (this.hasWhyTarget) this.whyTarget.replaceChildren();
  }

  showMade(card) {
    this.madeTarget.hidden = !card;
    if (!card) return;

    this.madeCharTarget.textContent = card.text;
    this.madeReadingTarget.replaceChildren(...this.reading(card));
    this.madeMeaningTarget.innerHTML = card.meaning ?? "";
  }

  settle(good) {
    this.state = "answered";
    this.unsent.total += 1;
    if (good) {
      this.correct += 1;
      this.unsent.right += 1;
    }
  }

  advance() {
    this.noteTarget.textContent = this.noteTarget.dataset.correct;
    this.timer = setTimeout(() => this.next(), PAUSE_MS);
  }

  offerNext() {
    this.nextTarget.hidden = false;
    this.nextTarget.focus({ preventScroll: true });
    this.nextTarget.scrollIntoView({ block: "nearest" });
  }

  finish() {
    this.state = "done";
    this.roundTarget.hidden = true;
    this.doneTarget.hidden = false;
    this.scoreTarget.textContent = this.scoreTarget.dataset.template
      .replace("%{correct}", this.correct)
      .replace("%{total}", this.itemsValue.length);
    this.scoreTarget.focus({ preventScroll: true });
    this.send();
  }

  send() {
    if (this.unsent.total === 0) return;

    const body = JSON.stringify({
      mode: this.modeValue,
      level: this.levelValue,
      ...this.unsent,
    });
    this.unsent = { right: 0, total: 0 };
    fetch(this.urlValue, {
      method: "POST",
      keepalive: true,
      headers: {
        "Content-Type": "application/json",
        "X-CSRF-Token": csrfToken(),
      },
      body,
    }).catch(() => {});
  }
}
