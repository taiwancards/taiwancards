import { drawCharacter } from "lib/character_drawing";
import PartsRound from "lib/parts_round";
import { strokeData } from "lib/stroke_data";

export default class extends PartsRound {
  static targets = ["canvas", "cue"];
  static values = { strokes: Object };

  ask() {
    this.readingTarget.replaceChildren(...this.reading(this.item));
    this.cueTarget.innerHTML = this.item.cue;
    this.canvasTarget.ariaLabel = this.canvasTarget.dataset.label;
    this.canvasTarget.replaceChildren();
    this.fillTiles(this.item.options.map((option) => option.part));
    void this.draw(false);
    this.fetchStrokes(this.itemsValue[this.position + 1]);
  }

  fetchStrokes(item) {
    this.drawings ??= new Map();
    if (!item) return null;
    if (!this.drawings.has(item.text)) {
      const drawing = strokeData(this.strokesValue[item.text])();
      drawing.catch(() => this.drawings.delete(item.text));
      this.drawings.set(item.text, drawing);
    }
    return this.drawings.get(item.text);
  }

  async draw(whole) {
    const { item } = this;
    try {
      const data = await this.fetchStrokes(item);
      if (item !== this.item || whole !== (this.state === "answered")) return;
      drawCharacter(this.canvasTarget, data, item.strokes, whole);
    } catch {
      if (item !== this.item) return;
      if (whole) this.canvasTarget.textContent = item.text;
      else this.skip();
    }
  }

  skip() {
    this.state = "answered";
    this.fillTiles([]);
    this.noteTarget.textContent = this.noteTarget.dataset.failed;
    this.offerNext();
  }

  pick(tile) {
    if (this.state !== "asking") return;

    const option = this.item.options[this.indexOf(tile)];
    const good = Boolean(option.right);
    this.settle(good);
    this.tileTargets[
      this.item.options.findIndex(({ right }) => right)
    ].dataset.state = "right";
    this.canvasTarget.ariaLabel = this.item.text;
    void this.draw(true);
    if (good) return this.advance();

    tile.dataset.state = "wrong";
    this.noteTarget.innerHTML = option.note;
    this.showMade(option.made);
    this.whyTarget.innerHTML = this.item.why;
    this.offerNext();
  }
}
