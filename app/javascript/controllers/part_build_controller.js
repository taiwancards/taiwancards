import PartsRound from "lib/parts_round";

export default class extends PartsRound {
  static targets = ["frame", "slot", "whole", "cue", "hint"];

  ask() {
    this.picked = [];
    this.readingTarget.replaceChildren(...this.reading(this.item));
    this.cueTarget.innerHTML = this.item.cue;
    this.hintTarget.textContent = this.item.column
      ? this.hintTarget.dataset.column
      : this.hintTarget.dataset.row;
    this.frameTarget.dataset.column = this.item.column;
    this.frameTarget.hidden = false;
    this.wholeTarget.hidden = true;
    this.fillTiles(this.item.tiles);
    this.fillSlots();
  }

  fillSlots() {
    this.slotTargets.forEach((slot, index) => {
      const part = this.picked[index]?.textContent ?? "";
      slot.textContent = part;
      slot.ariaLabel = `${slot.dataset.label} ${part}`.trim();
      slot.disabled = this.state !== "asking" || !this.picked[index];
    });
  }

  pick(tile) {
    if (this.state !== "asking") return;

    this.picked.push(tile);
    this.disable(tile);
    if (this.picked.length === this.slotTargets.length) this.grade();
    this.fillSlots();
  }

  undo() {
    if (this.state !== "asking") return;

    this.picked.forEach((tile) => (tile.disabled = false));
    this.picked = [];
    this.fillSlots();
  }

  grade() {
    const chosen = this.picked.map((tile) => tile.textContent);
    const good = chosen.join("") === this.item.parts.join("");
    this.settle(good);
    this.tileTargets.forEach((tile) => (tile.disabled = true));
    this.picked.forEach((tile, index) => {
      tile.dataset.state = this.item.parts.includes(chosen[index])
        ? "right"
        : "wrong";
    });
    this.frameTarget.hidden = true;
    this.wholeTarget.hidden = false;
    this.wholeTarget.textContent = this.item.text;
    if (good) return this.advance();

    this.explain(chosen);
    this.offerNext();
  }

  explain(chosen) {
    const made = this.item.made[chosen.join("")];
    const { order, other, neither } = this.noteTarget.dataset;
    const swapped = [...chosen].reverse().join("") === this.item.parts.join("");
    this.noteTarget.textContent = made ? other : swapped ? order : neither;
    this.showMade(made);
    this.whyTarget.replaceChildren(this.item.parts.join(" + "));
  }
}
