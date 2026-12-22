import { Controller } from "@hotwired/stimulus";
import { readingHtml } from "lib/mandarin_reading";

const STEP = 1.25;
const LARGEST = 2;

export default class extends Controller {
  static targets = [
    "card",
    "text",
    "zhuyin",
    "pinyin",
    "meaning",
    "official",
    "lines",
    "abbr",
    "abbrText",
    "abbrReading",
    "link",
    "empty",
    "viewport",
    "map",
    "zoom",
    "smaller",
    "larger",
  ];
  static values = { cards: Object };

  connect() {
    this.keyHandler = (event) => {
      if (event.key === "Escape") this.close();
    };
    document.addEventListener("keydown", this.keyHandler);
    this.scale = 1;
    this.zoomTarget.classList.replace("hidden", "flex");
    this.observer = new ResizeObserver(() => this.settle());
    this.observer.observe(this.viewportTarget);
  }

  disconnect() {
    document.removeEventListener("keydown", this.keyHandler);
    this.observer.disconnect();
  }

  settle() {
    if (this.viewportTarget.clientWidth === 0) return;
    if (!this.settled) {
      this.settled = true;
      this.center(...this.mapTarget.dataset.hub.split(",").map(Number));
    }
    this.limit();
  }

  get width() {
    return Number(this.mapTarget.dataset.width);
  }

  get smallest() {
    return Math.min(1, this.viewportTarget.clientWidth / this.width);
  }

  larger() {
    this.zoom(this.scale * STEP);
  }

  smaller() {
    this.zoom(this.scale / STEP);
  }

  zoom(scale) {
    const view = this.viewportTarget;
    const x = (view.scrollLeft + view.clientWidth / 2) / this.scale;
    const y = (view.scrollTop + view.clientHeight / 2) / this.scale;
    this.scale = Math.min(LARGEST, Math.max(this.smallest, scale));
    this.mapTarget.style.width = `${this.width * this.scale}px`;
    this.center(x, y);
    this.limit();
  }

  center(x, y) {
    const view = this.viewportTarget;
    view.scrollLeft = x * this.scale - view.clientWidth / 2;
    view.scrollTop = y * this.scale - view.clientHeight / 2;
  }

  limit() {
    this.smallerTarget.disabled = this.scale <= this.smallest;
    this.largerTarget.disabled = this.scale >= LARGEST;
  }

  mark(name) {
    this.element.querySelectorAll("[data-station]").forEach((node) => {
      const active = String(node.dataset.station === name);
      node.dataset.active = active;
      if (node.matches("button")) node.setAttribute("aria-pressed", active);
    });
  }

  reveal(name) {
    const circle = this.mapTarget.querySelector(
      `[data-station="${CSS.escape(name)}"] circle`,
    );
    this.center(circle.cx.baseVal.value, circle.cy.baseVal.value);
  }

  open(event) {
    const name = event.currentTarget.dataset.station;
    const card = this.cardsValue[name];
    if (!card) return;

    this.mark(name);

    this.textTarget.textContent = card.text;
    this.zhuyinTarget.innerHTML = card.zhuyin
      .split(" ")
      .map(
        (part) => `<span class="whitespace-nowrap">${readingHtml(part)}</span>`,
      )
      .join(" ");
    this.pinyinTarget.innerHTML = readingHtml(card.pinyin || "");
    this.meaningTarget.textContent = card.meaning || "";
    this.officialTarget.textContent = card.official;
    this.linesTarget.textContent = card.lines.join(" · ");
    this.abbrTextTarget.textContent = card.abbr || "";
    this.abbrReadingTarget.textContent = card.abbrReading || "";
    this.abbrTarget.classList.toggle("hidden", !card.abbr);
    this.abbrTarget.classList.toggle("inline-flex", !!card.abbr);
    this.linkTarget.classList.toggle("hidden", !card.href);
    this.linkTarget.classList.toggle("inline-flex", !!card.href);
    if (card.href) this.linkTarget.href = card.href;
    if (!this.mapTarget.contains(event.currentTarget)) this.reveal(name);

    this.emptyTarget.classList.add("hidden");
    this.cardTarget.classList.remove("hidden");
  }

  close() {
    this.mark(null);
    this.cardTarget.classList.add("hidden");
    this.emptyTarget.classList.remove("hidden");
  }
}
