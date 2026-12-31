import { Controller } from "@hotwired/stimulus";
import HanziLookup from "hanzi-lookup";

const PEN_SHARE = 0.022;

let dataPromise = null;

function loadData(url) {
  if (!dataPromise) {
    dataPromise = new Promise((resolve, reject) => {
      HanziLookup.init("moe", url, (success) =>
        success ? resolve(true) : reject(new Error("data")),
      );
    });
  }
  return dataPromise;
}

export default class extends Controller {
  static targets = ["canvas", "results", "status"];
  static values = {
    url: String,
    base: String,
    emit: Boolean,
    limit: { type: Number, default: 12 },
  };

  connect() {
    this.strokes = [];
    this.current = null;
    this.ctx = this.canvasTarget.getContext("2d");
    this.resize();
    this.drawGuides();
    this.pointerDown = (e) => this.start(e);
    this.pointerMove = (e) => this.move(e);
    this.pointerUp = (e) => this.end(e);
    this.pointerCancel = () => this.cancel();
    this.canvasTarget.addEventListener("pointerdown", this.pointerDown);
    this.canvasTarget.addEventListener("pointermove", this.pointerMove);
    this.canvasTarget.addEventListener("pointerup", this.pointerUp);
    this.canvasTarget.addEventListener("pointerleave", this.pointerUp);
    this.canvasTarget.addEventListener("pointercancel", this.pointerCancel);
    this.observer = new ResizeObserver(() => this.refit());
    this.observer.observe(this.canvasTarget);
    this.dataState = "loading";
    this.tooLong = false;
    this.revision = 0;
    this.showStatus();
    loadData(this.urlValue)
      .then(() => this.settle("ready"))
      .catch(() => this.settle("failed"));
  }

  settle(state) {
    this.dataState = state;
    this.showStatus();
  }

  disconnect() {
    this.canvasTarget.removeEventListener("pointerdown", this.pointerDown);
    this.canvasTarget.removeEventListener("pointermove", this.pointerMove);
    this.canvasTarget.removeEventListener("pointerup", this.pointerUp);
    this.canvasTarget.removeEventListener("pointerleave", this.pointerUp);
    this.canvasTarget.removeEventListener("pointercancel", this.pointerCancel);
    this.observer.disconnect();
  }

  refit() {
    const side = this.canvasTarget.clientWidth;
    if (!side || side === this.size) return;

    this.resize();
    this.repaint();
  }

  resize() {
    const side =
      this.canvasTarget.clientWidth ||
      this.canvasTarget.getBoundingClientRect().width;
    if (!side) return;

    const dpr = window.devicePixelRatio || 1;
    this.canvasTarget.style.height = `${side}px`;
    this.canvasTarget.width = side * dpr;
    this.canvasTarget.height = side * dpr;
    this.ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    this.size = side;
  }

  point(event) {
    const rect = this.canvasTarget.getBoundingClientRect();
    return [event.clientX - rect.left, event.clientY - rect.top];
  }

  start(event) {
    event.preventDefault();
    this.canvasTarget.setPointerCapture(event.pointerId);
    this.current = [this.point(event)];
    const [x, y] = this.current[0];
    this.ctx.beginPath();
    this.ctx.moveTo(x, y);
  }

  move(event) {
    if (!this.current) return;
    event.preventDefault();
    const events = event.getCoalescedEvents
      ? event.getCoalescedEvents()
      : [event];
    this.ctx.strokeStyle = "#10b981";
    this.ctx.lineWidth = Math.max(5, this.size * PEN_SHARE);
    this.ctx.lineCap = "round";
    this.ctx.lineJoin = "round";
    events.forEach((sample) => {
      const [x, y] = this.point(sample);
      this.current.push([x, y]);
      this.ctx.lineTo(x, y);
    });
    this.ctx.stroke();
  }

  end() {
    if (!this.current) return;
    if (this.current.length === 1) {
      const [x, y] = this.current[0];
      this.current.push([x + 1, y + 1]);
    }
    this.strokes.push(this.current);
    this.current = null;
    this.recognize();
  }

  cancel() {
    if (!this.current) return;
    this.current = null;
    this.repaint();
  }

  recognize() {
    if (this.strokes.length === 0) return;
    const analyzed = new HanziLookup.AnalyzedCharacter(this.strokes);
    const revision = ++this.revision;
    this.tooLong =
      analyzed.subStrokeCount > HanziLookup.MAX_CHARACTER_SUB_STROKE_COUNT;
    this.showStatus();
    if (this.tooLong) {
      this.resultsTarget.replaceChildren();
      return;
    }

    loadData(this.urlValue).then(
      () => {
        if (revision === this.revision) this.match(analyzed);
      },
      () => {},
    );
  }

  match(analyzed) {
    new HanziLookup.Matcher("moe", this.looseness()).match(
      analyzed,
      this.limitValue,
      (matches) => this.render(matches),
    );
  }

  forget() {
    this.revision++;
    this.tooLong = false;
    this.resultsTarget.replaceChildren();
    this.showStatus();
  }

  showStatus() {
    if (!this.hasStatusTarget) return;

    const { loading, failed, tooLong } = this.statusTarget.dataset;
    if (this.dataState === "failed") {
      this.setStatus(failed || "!");
    } else if (this.tooLong) {
      this.setStatus(tooLong || "!");
    } else if (this.dataState === "loading") {
      this.setStatus(loading || "…");
    } else {
      this.setStatus("");
    }
  }

  looseness() {
    return window.matchMedia("(pointer: coarse)").matches ? 0.25 : 0.15;
  }

  render(matches) {
    this.resultsTarget.replaceChildren();
    matches.forEach((match) => {
      this.resultsTarget.appendChild(
        this.emitValue ? this.chip(match) : this.link(match),
      );
    });
  }

  link(match) {
    const link = document.createElement("a");
    link.textContent = match.character;
    link.href = `${this.baseValue}/${encodeURIComponent(match.character)}`;
    link.lang = "zh-TW";
    link.className =
      "flex size-12 shrink-0 items-center justify-center rounded-lg border border-border text-2xl md:size-16 md:text-4xl hover:bg-primary/15 hover:text-primary";
    return link;
  }

  chip(match) {
    const chip = document.createElement("button");
    chip.type = "button";
    chip.textContent = match.character;
    chip.lang = "zh-TW";
    chip.className =
      "flex size-11 shrink-0 items-center justify-center rounded-lg border border-border text-2xl hover:bg-primary/15 hover:text-primary";
    chip.addEventListener("click", () => {
      this.dispatch("pick", { detail: { character: match.character } });
      this.clear();
    });
    return chip;
  }

  undo() {
    this.strokes.pop();
    this.repaint();
    if (this.strokes.length) this.recognize();
    else this.forget();
  }

  clear() {
    this.strokes = [];
    this.repaint();
    this.forget();
  }

  repaint() {
    this.ctx.clearRect(0, 0, this.canvasTarget.width, this.canvasTarget.height);
    this.drawGuides();
    this.ctx.strokeStyle = "#10b981";
    this.ctx.lineWidth = Math.max(5, this.size * PEN_SHARE);
    this.ctx.lineCap = "round";
    this.ctx.lineJoin = "round";
    this.strokes.forEach((stroke) => {
      this.ctx.beginPath();
      stroke.forEach(([x, y], i) =>
        i === 0 ? this.ctx.moveTo(x, y) : this.ctx.lineTo(x, y),
      );
      this.ctx.stroke();
    });
  }

  drawGuides() {
    const s = this.size;
    this.ctx.save();
    this.ctx.strokeStyle = "rgba(120,120,120,0.25)";
    this.ctx.lineWidth = 1;
    this.ctx.setLineDash([6, 6]);
    this.ctx.beginPath();
    this.ctx.moveTo(s / 2, 0);
    this.ctx.lineTo(s / 2, s);
    this.ctx.moveTo(0, s / 2);
    this.ctx.lineTo(s, s / 2);
    this.ctx.stroke();
    this.ctx.restore();
  }

  setStatus(text) {
    if (this.hasStatusTarget) this.statusTarget.textContent = text;
  }
}
