import PartsRound from "lib/parts_round";

export default class extends PartsRound {
  static targets = ["hint", "part", "count", "found", "foundTemplate"];

  ask() {
    this.left = this.item.total;
    this.clean = true;
    this.hintTarget.innerHTML = this.item.hint;
    this.partTarget.textContent = this.item.part;
    this.foundTarget.replaceChildren();
    this.fillTiles(this.item.tiles.map((tile) => tile.part));
    this.count();
  }

  count() {
    this.countTarget.textContent = this.countTarget.dataset.template
      .replace("%{found}", this.item.total - this.left)
      .replace("%{total}", this.item.total);
  }

  pick(tile) {
    if (this.state !== "asking") return;

    const { made, note } = this.item.tiles[this.indexOf(tile)];
    this.disable(tile);
    tile.dataset.state = made ? "right" : "wrong";
    if (!made) {
      this.clean = false;
      this.noteTarget.innerHTML = note;
      return;
    }

    this.noteTarget.replaceChildren();
    this.left -= 1;
    this.list(made);
    this.count();
    if (this.left > 0) return;

    this.settle(this.clean);
    this.tileTargets.forEach((other) => (other.disabled = true));
    this.offerNext();
  }

  list(card) {
    const row = this.foundTemplateTarget.content.cloneNode(true);
    row.querySelector("[data-part=char]").textContent = card.text;
    row
      .querySelector("[data-part=reading]")
      .replaceChildren(...this.reading(card));
    row.querySelector("[data-part=meaning]").innerHTML = card.meaning ?? "";
    this.foundTarget.append(row);
  }
}
