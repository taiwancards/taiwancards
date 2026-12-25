import { Controller } from "@hotwired/stimulus";

const KEYS = [
  "sign-in-started",
  "hints.zhuyin",
  "hints.pinyin",
  "pron_prelisten",
  "graded.translations",
  "cangjie.progress",
  "audio.rate",
  "character-sheet",
  "reading.size",
  "course-persona",
  "course-lesson-return",
  "exams.history",
  "exams.outbox",
  "map.translation",
];

const PREFIXES = [
  "layers.",
  "exams.attempt.",
  "course-lesson:",
  "starter-lesson:",
];

const STORES = ["localStorage", "sessionStorage"];

export default class extends Controller {
  connect() {
    STORES.forEach((name) => this.clear(name));
    this.element.remove();
  }

  clear(name) {
    try {
      const store = window[name];
      KEYS.forEach((key) => store.removeItem(key));
      Object.keys(store)
        .filter((key) => PREFIXES.some((prefix) => key.startsWith(prefix)))
        .forEach((key) => store.removeItem(key));
    } catch {}
  }
}
