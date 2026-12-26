import { Controller } from "@hotwired/stimulus";
import { drawCharacter } from "lib/character_drawing";
import { loadFontFile } from "lib/font_file";
import { drawGlyph, fontReady } from "lib/font_glyph";
import { moved, pinched, START } from "lib/placement";
import { strokeData } from "lib/stroke_data";

const HAN = /\p{Script=Han}/gu;
const KEYS = {
  ArrowLeft: [-1, 0],
  ArrowRight: [1, 0],
  ArrowUp: [0, -1],
  ArrowDown: [0, 1],
};
const NUDGE = 0.01;

export default class extends Controller {
  static targets = [
    "character",
    "script",
    "label",
    "progress",
    "status",
    "desk",
    "stage",
    "photo",
    "model",
    "transparency",
    "size",
    "turn",
    "swap",
  ];
  static values = { strokes: String, standard: String, messages: Object };

  connect() {
    this.pointers = new Map();
    this.placement = START;
    this.character = this.characterTarget.value;
    this.script = this.scriptTargets[0]?.dataset;
    void this.draw();
  }

  disconnect() {
    this.drawing = null;
    this.stopLoading();
    this.clear();
  }

  clear() {
    this.deskTarget.hidden = true;
    this.photoTarget.removeAttribute("src");
    if (this.address) URL.revokeObjectURL(this.address);
    this.address = null;
  }

  async pick({ target }) {
    const [file] = target.files;
    target.value = "";
    if (!file) return;

    this.clear();
    const address = URL.createObjectURL(file);
    this.address = address;
    this.photoTarget.src = address;
    try {
      await this.photoTarget.decode();
      if (this.address !== address) return;

      this.say("");
      this.deskTarget.hidden = false;
      this.reset();
    } catch {
      if (this.address !== address) return;

      this.clear();
      this.say("broken");
    }
  }

  type(event) {
    if (event.isComposing) return;

    const character = event.target.value.match(HAN)?.at(-1);
    if (!character) return;

    event.target.value = character;
    if (character === this.character) return;

    this.character = character;
    void this.draw();
  }

  choose({ currentTarget }) {
    this.script = currentTarget.dataset;
    this.scriptTargets.forEach((button) =>
      button.setAttribute("aria-pressed", button === currentTarget),
    );
    this.labelTargets.forEach(
      (label) => (label.hidden = label.dataset.script !== this.script.script),
    );
    void this.draw();
  }

  async draw() {
    const drawing = {};
    this.drawing = drawing;
    if (this.loading?.family !== this.script?.family) this.stopLoading();
    this.modelTarget.replaceChildren();
    this.say("");

    const current = () => this.drawing === drawing;
    if (this.script?.family) await this.drawFromFont(current);
    else await this.drawFromStrokes(current);
  }

  async drawFromStrokes(current) {
    const address = this.strokesValue.replace(
      "CHARACTER",
      encodeURIComponent(this.character),
    );
    try {
      const data = await strokeData(address)();
      if (current()) drawCharacter(this.modelTarget, data, [], true);
    } catch {
      if (current()) this.say("absent");
    }
  }

  async drawFromFont(current) {
    const { family, url, bytes, gaps } = this.script;
    if (
      !this.standardValue.includes(this.character) ||
      gaps.includes(this.character)
    ) {
      this.progressTarget.hidden = true;
      this.say("absent");
      return;
    }

    try {
      if (!fontReady(family)) await this.download(family, url, Number(bytes));
    } catch {
      if (current()) this.say("failed");
      return;
    } finally {
      if (current()) this.progressTarget.hidden = true;
    }
    if (!current()) return;

    this.say("");
    drawGlyph(this.modelTarget, this.character, family);
  }

  download(family, url, bytes) {
    this.progressTarget.hidden = false;
    this.say("loading");
    if (this.loading) return this.loading.file;

    const aborter = new AbortController();
    this.progressTarget.value = 0;
    const file = loadFontFile({
      url,
      family,
      bytes,
      signal: aborter.signal,
      progress: (share) => (this.progressTarget.value = share),
    }).finally(() => {
      if (this.loading?.file === file) this.loading = null;
    });
    this.loading = { family, file, aborter };
    return file;
  }

  stopLoading() {
    this.loading?.aborter.abort();
    this.loading = null;
    this.progressTarget.hidden = true;
  }

  grab(event) {
    this.stageTarget.setPointerCapture(event.pointerId);
    if (this.pointers.size < 2)
      this.pointers.set(event.pointerId, this.point(event));
  }

  drag(event) {
    const before = this.pointers.get(event.pointerId);
    if (!before) return;

    const old = [...this.pointers.values()];
    const now = this.point(event);
    this.pointers.set(event.pointerId, now);
    this.place(
      old.length === 2
        ? pinched(this.placement, old, [...this.pointers.values()], this.bounds)
        : moved(
            this.placement,
            now.x - before.x,
            now.y - before.y,
            this.bounds,
          ),
    );
  }

  release(event) {
    this.pointers.delete(event.pointerId);
  }

  nudge(event) {
    const step = KEYS[event.key];
    if (!step) return;

    event.preventDefault();
    const [x, y] = step.map((part) => part * NUDGE);
    this.place(moved(this.placement, x, y, this.bounds));
  }

  adjust() {
    this.place({
      ...this.placement,
      size: Number(this.sizeTarget.value),
      turn: Number(this.turnTarget.value),
    });
    this.shade();
  }

  swap() {
    this.photoOnTop = !this.photoOnTop;
    this.shade();
  }

  reset() {
    this.photoOnTop = false;
    this.transparencyTarget.value = this.transparencyTarget.defaultValue;
    this.place(START);
    this.shade();
  }

  place(placement) {
    this.placement = placement;
    const { x, y, size, turn } = placement;
    this.sizeTarget.value = size;
    this.turnTarget.value = turn;
    this.modelTarget.style.transform = `translate(${x * 100}cqw, ${y * 100}cqw) rotate(${turn}deg) scale(${size})`;
  }

  shade() {
    const seen = 1 - Number(this.transparencyTarget.value);
    this.stageTarget.dataset.top = this.photoOnTop ? "photo" : "model";
    this.swapTarget.setAttribute("aria-pressed", this.photoOnTop);
    this.photoTarget.style.opacity = this.photoOnTop ? seen : 1;
    this.modelTarget.style.opacity = this.photoOnTop ? 1 : seen;
  }

  point(event) {
    const { left, top, width, height } =
      this.stageTarget.getBoundingClientRect();
    return {
      x: (event.clientX - left - width / 2) / width,
      y: (event.clientY - top - height / 2) / width,
    };
  }

  get bounds() {
    const { width, height } = this.stageTarget.getBoundingClientRect();
    return { x: 0.5, y: height / width / 2 };
  }

  say(name) {
    this.statusTarget.textContent = this.messagesValue[name] || "";
  }
}
