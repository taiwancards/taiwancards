import { Controller } from "@hotwired/stimulus";
import { csrfToken } from "lib/csrf";
import { activatesFocus, typingElsewhere } from "lib/hotkeys";
import { readingHtml } from "lib/mandarin_reading";

export default class extends Controller {
  static targets = [
    "card",
    "glyph",
    "reading",
    "reveal",
    "counter",
    "known",
    "meaning",
    "normal",
    "board",
    "summary",
    "left",
  ];
  static values = { items: Array, url: String };

  connect() {
    this.keyHandler = (event) => this.onKey(event);
    document.addEventListener("keydown", this.keyHandler);
    this.begin();
  }

  disconnect() {
    document.removeEventListener("keydown", this.keyHandler);
    void this.flush({ keepalive: true });
  }

  begin() {
    this.queue = [...this.itemsValue];
    this.planned = this.queue.length;
    this.marked = { known: [], meaning: [], normal: [] };
    this.sent = { known: 0, meaning: 0, normal: 0 };
    this.render();
  }

  render() {
    if (this.queue.length === 0) return this.finish();

    this.current = this.queue[0];
    this.glyphTarget.textContent = this.current.text;
    this.readingTarget.innerHTML = readingHtml(this.current.zhuyin || "");
    this.counterTarget.textContent = `${this.planned - this.queue.length} / ${this.planned}`;
    this.toggleReading(false);
    this.resetCard();
  }

  onKey(event) {
    if (typingElsewhere(event)) return;
    if (event.key === "ArrowRight") {
      event.preventDefault();
      this.mark("known");
    } else if (event.key === "ArrowLeft") {
      event.preventDefault();
      this.mark("normal");
    } else if (event.key === "ArrowDown") {
      event.preventDefault();
      this.mark("meaning");
    } else if (event.key === " " && !activatesFocus(event)) {
      event.preventDefault();
      this.toggleReading(true);
    }
  }

  markKnown() {
    this.mark("known");
  }

  markMeaning() {
    this.mark("meaning");
  }

  markNormal() {
    this.mark("normal");
  }

  showReading() {
    this.toggleReading(true);
  }

  toggleReading(shown) {
    this.readingTarget.hidden = !shown;
    this.revealTarget.hidden = shown || !this.current.zhuyin;
  }

  mark(answer) {
    if (!this.current) return;

    this.marked[answer].push(this.current.id);
    this.queue.shift();
    this.render();
  }

  start(event) {
    if (event.target.closest("button, a")) return;
    this.startX = event.clientX;
    this.dragging = true;
  }

  move(event) {
    if (!this.dragging) return;
    const dx = event.clientX - this.startX;
    this.cardTarget.style.transition = "";
    this.cardTarget.style.transform = `translateX(${dx * 0.5}px) rotate(${dx * 0.02}deg)`;
  }

  end(event) {
    if (!this.dragging) return;
    this.dragging = false;
    const dx = event.clientX - this.startX;

    if (Math.abs(dx) < 40) return this.resetCard();
    this.mark(dx > 0 ? "known" : "normal");
  }

  resetCard() {
    this.cardTarget.style.transition = "transform 120ms ease-out";
    this.cardTarget.style.transform = "";
  }

  finish() {
    this.current = null;
    for (const answer of Object.keys(this.marked))
      this[`${answer}Target`].textContent = this.marked[answer].length;
    this.boardTarget.classList.add("hidden");
    this.summaryTarget.classList.remove("hidden");
    void this.flush();
  }

  async flush({ keepalive = false } = {}) {
    if (this.flushing && !keepalive) return;
    if (!this.marked) return;
    const answers = Object.keys(this.marked);
    const pending = Object.fromEntries(
      answers.map((answer) => [
        answer,
        this.marked[answer].slice(this.sent[answer]),
      ]),
    );
    if (answers.every((answer) => pending[answer].length === 0)) return;

    this.flushing = true;
    const response = await fetch(this.urlValue, {
      method: "POST",
      keepalive,
      headers: {
        "Content-Type": "application/json",
        "X-CSRF-Token": csrfToken(),
      },
      body: JSON.stringify(pending),
    }).catch(() => null);
    this.flushing = false;
    if (!response?.ok) return;

    for (const answer of answers) this.sent[answer] += pending[answer].length;
  }
}
