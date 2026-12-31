import HanziWriter from "hanzi-writer";
import { strokeData } from "lib/stroke_data";

const FALLBACK_SIDE = 240;
const PADDING_SHARE = 0.04;
const PEN_SHARE = 0.03;
const BLANK = "＿";
const ACTIVE_CHIP = ["border-primary", "bg-primary/10"];
const WRITTEN_CHIP = ["border-emerald-500", "text-emerald-700"];

export class WritingStage {
  constructor({ box, squares, chips }) {
    this.box = box;
    this.squares = squares;
    this.chips = chips;
    this.side = box.clientWidth || FALLBACK_SIDE;
    this.writers = squares.map((square) => this.write(square));
    this.show(0);
    this.observer = new ResizeObserver(() => this.fit());
    this.observer.observe(box);
  }

  get size() {
    return this.writers.length;
  }

  write(square) {
    return HanziWriter.create(square, square.dataset.char, {
      width: this.side,
      height: this.side,
      padding: Math.round(this.side * PADDING_SHARE),
      showCharacter: false,
      showOutline: false,
      strokeColor: "#18181b",
      outlineColor: "#d4d4d8",
      drawingColor: "#10b981",
      drawingWidth: Math.round(this.side * PEN_SHARE),
      strokeAnimationSpeed: 1,
      delayBetweenStrokes: 250,
      charDataLoader: strokeData(square.dataset.url),
      onLoadCharDataError: () => {},
    });
  }

  fit() {
    const side = this.box.clientWidth;
    if (!side || side === this.side) return;

    this.side = side;
    this.writers.forEach((writer) =>
      writer.updateDimensions({
        width: side,
        height: side,
        padding: Math.round(side * PADDING_SHARE),
      }),
    );
  }

  show(index) {
    this.index = index;
    this.squares.forEach((square, position) => {
      square.hidden = position !== index;
    });
    this.chips.forEach((chip, position) =>
      this.paint(chip, ACTIVE_CHIP, position === index),
    );
    return this.writers[index];
  }

  name(index, known) {
    const chip = this.chips[index];
    chip.querySelector("[data-char-slot]").textContent = known
      ? this.squares[index].dataset.char
      : BLANK;
  }

  markWritten(index, written = true) {
    if (written) this.name(index, true);
    this.paint(this.chips[index], WRITTEN_CHIP, written);
  }

  clear({ named, outlined }) {
    this.writers.forEach((writer, index) => {
      writer.cancelQuiz();
      writer.hideCharacter({ duration: 0 });
      if (outlined) writer.showOutline({ duration: 0 });
      else writer.hideOutline({ duration: 0 });
      this.markWritten(index, false);
      this.name(index, named);
    });
  }

  paint(chip, classes, on) {
    classes.forEach((name) => chip.classList.toggle(name, on));
  }

  release() {
    this.observer.disconnect();
    this.writers.forEach((writer) => writer.cancelQuiz());
  }
}
