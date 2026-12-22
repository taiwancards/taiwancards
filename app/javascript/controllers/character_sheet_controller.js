import { Controller } from "@hotwired/stimulus";

const KEY = "character-sheet";
const YEAR = 60 * 60 * 24 * 365;
const PAGES = { a4: "A4 landscape", letter: "letter landscape" };

export default class extends Controller {
  static targets = ["column", "pinyin", "paper", "page"];

  connect() {
    const saved = this.load();
    this.columnTargets.forEach((box) => {
      if (saved.columns) box.checked = saved.columns.includes(box.value);
    });
    this.paperTarget.value = PAGES[saved.paper] ? saved.paper : "a4";
    this.pinyinTarget.checked =
      !document.documentElement.classList.contains("no-pinyin");
    this.apply();
  }

  change() {
    this.save();
    this.apply();
  }

  apply() {
    this.columnTargets.forEach((box) =>
      this.element.classList.toggle(`show-${box.value}`, box.checked),
    );
    this.pageTarget.textContent = `@page { size: ${PAGES[this.paperTarget.value]}; margin: 10mm; }`;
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
    const columns = this.columnTargets
      .filter((box) => box.checked)
      .map((box) => box.value);
    try {
      localStorage.setItem(
        KEY,
        JSON.stringify({ columns, paper: this.paperTarget.value }),
      );
    } catch (error) {}
  }
}
