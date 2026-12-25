import { Controller } from "@hotwired/stimulus";
import { readyFile } from "lib/ready_sheet";

const KEY = "character-sheet";
const YEAR = 60 * 60 * 24 * 365;
const MARGIN = "9mm 10mm 7mm";
const PAGES = { a4: "A4 landscape", letter: "letter landscape" };

export default class extends Controller {
  static targets = ["column", "pinyin", "paper", "page", "print", "download"];
  static values = { ready: Array, pdfs: Object };

  connect() {
    const saved = this.load();
    this.columnTargets.forEach((box) => {
      if (saved.columns) box.checked = saved.columns.includes(box.value);
    });
    this.paperTarget.value = PAGES[saved.paper] ? saved.paper : "a4";
    this.apply();
    this.reflect();
    this.observer = new MutationObserver(() => this.reflect());
    this.observer.observe(document.documentElement, {
      attributeFilter: ["class"],
    });
    this.element.dataset.ready = "true";
  }

  disconnect() {
    this.observer.disconnect();
  }

  change() {
    this.save();
    this.apply();
  }

  apply() {
    this.columnTargets.forEach((box) =>
      this.element.classList.toggle(`show-${box.value}`, box.checked),
    );
    this.pageTarget.textContent = `@page { size: ${PAGES[this.paperTarget.value]}; margin: ${MARGIN}; }`;
    this.offer();
  }

  reflect() {
    this.pinyinTarget.checked = this.readings() === "pinyin";
    this.offer();
  }

  offer() {
    const file = readyFile({
      columns: this.columns(),
      paper: this.paperTarget.value,
      readings: this.readings(),
      ready: this.readyValue,
      files: this.pdfsValue,
    });
    if (this.hasDownloadTarget) {
      this.downloadTarget.hidden = !file;
      if (file) this.downloadTarget.href = file;
    }
    this.printTarget.hidden = Boolean(file);
  }

  columns() {
    return this.columnTargets
      .filter((box) => box.checked)
      .map((box) => box.value);
  }

  readings() {
    const root = document.documentElement.classList;
    if (root.contains("no-zhuyin")) return "off";

    return root.contains("no-pinyin") ? "zhuyin" : "pinyin";
  }

  pinyin() {
    const on = this.pinyinTarget.checked;
    const root = document.documentElement.classList;

    root.toggle("no-pinyin", !on);
    root.remove("no-zhuyin");
    document.cookie = `readings=${on ? "pinyin" : "zhuyin"}; path=/; max-age=${YEAR}; samesite=lax`;
    document
      .querySelectorAll('[data-controller~="readings"]')
      .forEach((element) =>
        element.dispatchEvent(new CustomEvent("readings:reflect")),
      );
  }

  print() {
    window.print();
  }

  load() {
    const fallback = { columns: null, paper: "a4" };
    try {
      const saved = JSON.parse(localStorage.getItem(KEY) || "{}");
      return {
        ...fallback,
        ...saved,
        columns: Array.isArray(saved.columns) ? saved.columns : null,
      };
    } catch (error) {
      return fallback;
    }
  }

  save() {
    try {
      localStorage.setItem(
        KEY,
        JSON.stringify({
          columns: this.columns(),
          paper: this.paperTarget.value,
        }),
      );
    } catch (error) {}
  }
}
