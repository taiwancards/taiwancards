import { Controller } from "@hotwired/stimulus";
import { readingHtml } from "lib/mandarin_reading";

export default class extends Controller {
  static targets = [
    "card",
    "text",
    "zhuyin",
    "pinyin",
    "meaning",
    "note",
    "pair",
    "pairLabel",
    "pairText",
    "pairReading",
    "link",
    "empty",
  ];
  static values = { cards: Object };

  connect() {
    this.keyHandler = (event) => {
      if (event.key === "Escape") this.close();
    };
    document.addEventListener("keydown", this.keyHandler);
  }

  disconnect() {
    document.removeEventListener("keydown", this.keyHandler);
  }

  open(event) {
    const name = event.currentTarget.dataset.station;
    const card = this.cardsValue[name];
    if (!card) return;

    this.element.querySelectorAll("[data-station]").forEach((node) => {
      node.dataset.active = String(node.dataset.station === name);
    });

    this.textTarget.textContent = card.text;
    this.zhuyinTarget.innerHTML = readingHtml(card.zhuyin || "");
    this.pinyinTarget.innerHTML = readingHtml(card.pinyin || "");
    this.meaningTarget.textContent = card.meaning || "";
    this.noteTarget.textContent = card.note || "";
    this.noteTarget.classList.toggle("hidden", !card.note);
    this.pairLabelTarget.textContent = card.pairLabel || "";
    this.pairTextTarget.textContent = card.pairText || "";
    this.pairReadingTarget.innerHTML = readingHtml(card.pairReading || "");
    this.pairTarget.classList.toggle("hidden", !card.pairText);
    this.pairTarget.classList.toggle("inline-flex", !!card.pairText);
    this.linkTarget.href = card.href;

    this.emptyTarget.classList.add("hidden");
    this.cardTarget.classList.remove("hidden");
  }

  close() {
    this.element.querySelectorAll("[data-station]").forEach((node) => {
      node.dataset.active = "false";
    });
    this.cardTarget.classList.add("hidden");
    this.emptyTarget.classList.remove("hidden");
  }
}
