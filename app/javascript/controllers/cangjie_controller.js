import { Controller } from "@hotwired/stimulus";
import { positionKey } from "lib/hotkeys";
import { QuickPress } from "lib/quick_press";

export default class extends Controller {
  static targets = ["output", "code", "radicals", "candidates", "key"];
  static values = { url: String };

  connect() {
    this.quick = new QuickPress();
    this.buffer = "";
    this.lookup = {};
    this.codes = [];
    this.abort = new AbortController();
    fetch(this.urlValue, { signal: this.abort.signal })
      .then((r) => r.json())
      .then((data) => {
        this.lookup = data;
        this.codes = Object.keys(data).sort(
          (a, b) => a.length - b.length || (a < b ? -1 : 1),
        );
        this.refresh();
      })
      .catch(() => {});
  }

  disconnect() {
    this.abort.abort();
  }

  get radicals() {
    this.radicalMap ??= Object.fromEntries(
      this.keyTargets.map((key) => [key.dataset.key, key.dataset.radical]),
    );
    return this.radicalMap;
  }

  keydown(event) {
    const key = positionKey(event);

    if (/^[a-zA-Z]$/.test(key)) {
      event.preventDefault();
      this.type(key.toLowerCase());
    } else if (key === " " && this.buffer) {
      event.preventDefault();
      this.pick(0);
    } else if (/^[1-9]$/.test(key) && this.candidates().length) {
      event.preventDefault();
      this.pick(Number(key) - 1);
    } else if (key === "Backspace" && this.buffer) {
      event.preventDefault();
      this.erase();
    } else if (key === "Escape") {
      this.reset();
    }
  }

  beforeinput(event) {
    if (!event.cancelable) return;
    const data = event.data || "";

    if (event.inputType === "deleteContentBackward" && this.buffer) {
      event.preventDefault();
      this.erase();
    } else if (/^[a-zA-Z]$/.test(data)) {
      event.preventDefault();
      this.type(data.toLowerCase());
    } else if (data === " " && this.buffer) {
      event.preventDefault();
      this.pick(0);
    } else if (/^[1-9]$/.test(data) && this.candidates().length) {
      event.preventDefault();
      this.pick(Number(data) - 1);
    }
  }

  hold(event) {
    this.quick.hold(event, (button) => this.run(button));
  }

  quiet(event) {
    this.quick.quiet(event);
  }

  tap(event) {
    this.quick.tap(event, (button) => this.run(button));
  }

  run(button) {
    if (button.dataset.key) this.type(button.dataset.key);
    else if (button.dataset.role === "erase") this.erase();
    else if (this.buffer) this.pick(0);
  }

  clear() {
    this.reset();
  }

  type(letter) {
    if (this.buffer.length < 5) this.buffer += letter;
    this.flash(letter);
    this.refresh();
  }

  erase() {
    this.buffer = this.buffer.slice(0, -1);
    this.refresh();
  }

  reset() {
    this.buffer = "";
    this.refresh();
  }

  candidates() {
    if (!this.buffer) return [];
    if (this.cached?.buffer === this.buffer) return this.cached.list;
    const exact = this.lookup[this.buffer] || [];
    const seen = new Set(exact);
    const result = [...exact];
    for (const code of this.codes) {
      if (code.length <= this.buffer.length || !code.startsWith(this.buffer))
        continue;
      for (const char of this.lookup[code]) {
        if (!seen.has(char)) {
          seen.add(char);
          result.push(char);
        }
      }
      if (result.length >= 60) break;
    }
    this.cached = { buffer: this.buffer, list: result };
    return result;
  }

  pick(index) {
    const char = this.candidates()[index];
    if (!char) return;
    this.insert(char);
    this.buffer = "";
    this.refresh();
  }

  choose(event) {
    this.pick(Number(event.currentTarget.dataset.index));
    if (!window.matchMedia("(pointer: coarse)").matches)
      this.outputTarget.focus();
  }

  insert(text) {
    const el = this.outputTarget;
    const start = el.selectionStart ?? el.value.length;
    const end = el.selectionEnd ?? el.value.length;
    el.value = el.value.slice(0, start) + text + el.value.slice(end);
    const caret = start + text.length;
    el.setSelectionRange(caret, caret);
  }

  refresh() {
    this.codeTarget.textContent = this.buffer;
    this.radicalsTarget.textContent = this.buffer
      .split("")
      .map((letter) => this.radicals[letter] || "")
      .join("");
    this.candidatesTarget.replaceChildren();
    this.candidates()
      .slice(0, 20)
      .forEach((char, index) => {
        const chip = document.createElement("button");
        chip.type = "button";
        chip.lang = "zh-TW";
        chip.dataset.index = index;
        chip.dataset.action = "cangjie#choose";
        chip.className = "cj-strip-button";
        const badge = document.createElement("span");
        badge.className = "text-xs text-muted-foreground";
        badge.textContent = index + 1;
        chip.replaceChildren(badge, document.createTextNode(char));
        this.candidatesTarget.appendChild(chip);
      });
  }

  flash(letter) {
    const key = this.keyTargets.find((k) => k.dataset.key === letter);
    if (!key) return;
    key.dataset.lit = "true";
    setTimeout(() => delete key.dataset.lit, 150);
  }
}
