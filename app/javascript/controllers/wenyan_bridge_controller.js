import { Controller } from "@hotwired/stimulus";
import { arrowPath, linkedPairs } from "lib/bridge_arrows";

const SVG = "http://www.w3.org/2000/svg";

export default class extends Controller {
  static targets = ["arrows", "old", "new"];

  connect() {
    this.pairs = linkedPairs(this.newTargets.map((word) => word.dataset.from));
    this.observer = new ResizeObserver(() => this.draw());
    [this.element, ...this.oldTargets, ...this.newTargets].forEach((part) => {
      this.observer.observe(part);
    });
  }

  disconnect() {
    this.observer.disconnect();
  }

  draw() {
    this.element.classList.remove("is-tall");
    const tall = this.wrapped(this.oldTargets) || this.wrapped(this.newTargets);
    this.element.classList.toggle("is-tall", tall);
    const frame = this.element.getBoundingClientRect();
    this.arrowsTarget.setAttribute(
      "viewBox",
      `0 0 ${frame.width} ${frame.height}`,
    );
    this.paths = this.pairs.map(([from, to]) => {
      const path = document.createElementNS(SVG, "path");
      const old = this.oldTargets[from].getBoundingClientRect();
      const now = this.newTargets[to].getBoundingClientRect();
      path.setAttribute("d", arrowPath(old, now, frame, tall));
      path.dataset.role = this.oldTargets[from].dataset.role;
      return path;
    });
    this.arrowsTarget.replaceChildren(...this.paths);
    this.paint();
  }

  wrapped(words) {
    const [first] = words;
    return words.some(
      (word) => word.offsetTop >= first.offsetTop + first.offsetHeight,
    );
  }

  light(event) {
    this.lit = event.currentTarget;
    this.paint();
  }

  rest() {
    this.lit = null;
    this.paint();
  }

  paint() {
    const chosen = this.group();
    this.element.classList.toggle("is-focused", chosen !== null);
    this.oldTargets.forEach((word, index) => {
      word.classList.toggle("is-lit", Boolean(chosen?.old.has(index)));
    });
    this.newTargets.forEach((word, index) => {
      word.classList.toggle("is-lit", Boolean(chosen?.now.has(index)));
    });
    this.paths?.forEach((path, index) => {
      const [from, to] = this.pairs[index];
      path.classList.toggle(
        "is-lit",
        Boolean(chosen?.old.has(from) && chosen.now.has(to)),
      );
    });
  }

  group() {
    if (!this.lit) return null;
    const old = this.oldTargets.indexOf(this.lit);
    const now = this.newTargets.indexOf(this.lit);
    const linked = this.pairs.filter(
      ([from, to]) => from === old || to === now,
    );
    return {
      old: new Set([...linked.map(([from]) => from), old]),
      now: new Set([...linked.map(([, to]) => to), now]),
    };
  }
}
