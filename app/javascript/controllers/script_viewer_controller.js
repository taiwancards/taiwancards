import { Controller } from "@hotwired/stimulus";
import { loadFontFile } from "lib/font_file";

const HAN = /\p{Script=Han}/u;
const SLOT = "CHARACTER";

export default class extends Controller {
  static targets = [
    "form",
    "input",
    "hint",
    "glyph",
    "strokes",
    "column",
    "note",
    "history",
    "eras",
    "strip",
  ];
  static values = { standard: String, composed: String, strokes: String };

  connect() {
    this.aborter = new AbortController();
    this.standard = new Set(this.standardValue);
    this.columnTargets.forEach((column) =>
      this.paint(column, this.loaded(column) ? "ready" : "idle"),
    );
  }

  disconnect() {
    this.aborter.abort();
  }

  async show(event) {
    event.preventDefault();
    const character = this.inputTarget.value.match(HAN)?.[0];
    this.asked = character;
    const accepted = Boolean(character) && (await this.accepts(character));
    if (this.asked !== character) return;

    this.hintTarget.textContent = accepted ? "" : this.hintTarget.dataset.text;
    if (accepted) this.draw(character);
  }

  async accepts(character) {
    if (this.standard.has(character)) return true;

    try {
      const { signal } = this.aborter;
      return (await fetch(this.strokesUrl(character), { signal })).ok;
    } catch {
      return false;
    }
  }

  draw(character) {
    this.inputTarget.value = character;
    this.glyphTargets.forEach((glyph) => (glyph.textContent = character));
    this.columnTargets.forEach((column) => {
      column.hidden =
        !this.standard.has(character) ||
        column.dataset.gaps.includes(character);
    });
    this.drawNote(character);
    this.drawStrokes(character);
    this.drawHistory(character);
    this.stripTargets.forEach((strip) => this.sortWorks(strip, character));
    this.remember(character);
  }

  drawNote(character) {
    const seal = this.composedValue.includes(character)
      ? "seal_composed"
      : "seal_attested";
    if (this.noteTargets.length < 2) return;

    this.noteTargets.forEach(
      (note) => (note.hidden = note.dataset.key !== seal),
    );
  }

  drawStrokes(character) {
    const fresh = this.strokesTarget.cloneNode(true);
    fresh.dataset.hanziWriterCharValue = character;
    fresh.dataset.hanziWriterUrlValue = this.strokesUrl(character);
    fresh.querySelector("[data-hanzi-writer-target=canvas]").replaceChildren();
    this.strokesTarget.replaceWith(fresh);
  }

  drawHistory(character) {
    this.erasTargets.forEach(
      (eras) => (eras.hidden = eras.dataset.character !== character),
    );
    this.historyTarget.hidden = this.erasTargets.every((eras) => eras.hidden);
  }

  sortWorks(strip, character) {
    const rank = ({ dataset }) =>
      Number(dataset.position) -
      (dataset.characters.includes(character) ? strip.children.length : 0);
    strip.append(...[...strip.children].sort((a, b) => rank(a) - rank(b)));
    strip.scrollLeft = 0;
  }

  remember(character) {
    const url = new URL(location.href);
    url.searchParams.set("char", character);
    history.replaceState(history.state, "", url);
  }

  async load({ currentTarget }) {
    const column = this.columnTargets.find((one) =>
      one.contains(currentTarget),
    );
    const { url, family, bytes } = column.dataset;
    const { signal } = this.aborter;
    this.paint(column, "loading");

    try {
      await loadFontFile({
        url,
        family,
        bytes: Number(bytes),
        signal,
        progress: (share) => (column.querySelector("progress").value = share),
      });
      this.paint(column, "ready");
    } catch {
      if (!signal.aborted) this.paint(column, "failed");
    }
  }

  loaded(column) {
    return [...document.fonts].some(
      (face) =>
        face.status === "loaded" &&
        face.family.replace(/["']/g, "") === column.dataset.family,
    );
  }

  paint(column, state) {
    const button = column.querySelector("button");
    const progress = column.querySelector("progress");
    const status = column.querySelector("[role=status]");
    column.dataset.state = state;
    button.hidden = state === "ready";
    button.disabled = state === "loading";
    progress.hidden = state !== "loading";
    if (state === "loading") progress.value = 0;
    status.textContent = status.dataset[state] ?? "";
    column.querySelector("[data-script-viewer-target=glyph]").hidden =
      state !== "ready";
  }

  strokesUrl(character) {
    return this.strokesValue.replace(SLOT, encodeURIComponent(character));
  }
}
