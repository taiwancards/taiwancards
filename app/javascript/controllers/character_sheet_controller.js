import { Controller } from "@hotwired/stimulus";
import { logPrint } from "lib/print_log";
import { readyFile } from "lib/ready_sheet";
import { fetchPart, partAddresses } from "lib/sheet_rows";

const KEY = "character-sheet";
const YEAR = 60 * 60 * 24 * 365;
const MARGIN = "9mm 10mm 7mm";
const AHEAD = "1500px";
const PAGES = { a4: "A4 landscape", letter: "letter landscape" };

function loadStylesheet(address) {
  return new Promise((done, failed) => {
    const link = document.createElement("link");
    link.rel = "stylesheet";
    link.href = address;
    link.addEventListener("load", done, { once: true });
    link.addEventListener("error", failed, { once: true });
    document.head.append(link);
  });
}

export default class extends Controller {
  static targets = [
    "column",
    "pinyin",
    "paper",
    "page",
    "print",
    "download",
    "rest",
  ];
  static values = {
    ready: Array,
    pdfs: Object,
    parts: Number,
    rows: String,
    level: Number,
    log: String,
    faces: Array,
  };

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
    this.waiting = partAddresses(this.rowsValue, this.partsValue);
    this.element.dataset.ready = "true";
  }

  disconnect() {
    this.observer.disconnect();
    this.scrolling?.disconnect();
  }

  async loadFaces() {
    const addresses = this.facesValue;
    this.facesValue = [];
    await Promise.all(addresses.map(loadStylesheet));
  }

  restTargetConnected(rest) {
    this.scrolling = new IntersectionObserver(
      ([entry]) => {
        this.near = entry.isIntersecting;
        if (this.near) void this.follow();
      },
      { rootMargin: AHEAD },
    );
    this.scrolling.observe(rest);
  }

  async follow() {
    if (this.following) return;

    this.following = true;
    try {
      while (this.near && this.waiting.length) {
        await this.addPart();
        await new Promise((done) => requestAnimationFrame(() => done()));
        this.near = this.closeToEnd();
      }
    } catch {
      this.near = false;
    } finally {
      this.following = false;
    }
  }

  closeToEnd() {
    if (!this.hasRestTarget) return false;

    const { top } = this.restTarget.getBoundingClientRect();
    return top < window.innerHeight + Number.parseInt(AHEAD, 10);
  }

  addPart() {
    this.adding ||= this.placePart().finally(() => {
      this.adding = null;
    });
    return this.adding;
  }

  async placePart() {
    const html = await fetchPart(this.waiting[0]);
    if (!this.element.isConnected) return;

    this.element
      .querySelector(".sheet-table > tfoot")
      .insertAdjacentHTML("beforebegin", html);
    this.waiting.shift();
    if (!this.waiting.length) this.restTarget.remove();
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

  async print() {
    this.printTarget.disabled = true;
    try {
      await this.loadFaces();
      while (this.waiting.length) await this.addPart();
      document.body.getBoundingClientRect();
      await document.fonts.ready;
      window.print();
      logPrint(this.logValue, "characters", {
        level: String(this.levelValue),
        columns: this.columns().join(","),
        paper: this.paperTarget.value,
        readings: this.readings(),
      });
    } catch {
      if (this.hasRestTarget)
        window.location.assign(this.restTarget.querySelector("a").href);
      else window.print();
    } finally {
      this.printTarget.disabled = false;
    }
  }

  shortcut(event) {
    if (event.key.toLowerCase() !== "p") return;
    if (!event.metaKey && !event.ctrlKey) return;

    event.preventDefault();
    if (this.logValue) void this.print();
    else this.printTarget.click();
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
    } catch {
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
    } catch {}
  }
}
