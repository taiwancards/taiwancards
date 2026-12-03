import { Controller } from "@hotwired/stimulus";
import HanziWriter from "hanzi-writer";
import { strokeData } from "lib/stroke_data";

export default class extends Controller {
  static targets = ["canvas", "status"];
  static values = {
    char: String,
    url: String,
    size: { type: Number, default: 220 },
    lazy: { type: Boolean, default: false },
  };

  connect() {
    if (!this.lazyValue) this.create();
  }

  open() {
    if (!this.element.open || this.writer) return;
    this.create();
    this.animate();
  }

  create() {
    const side = this.canvasTarget.clientWidth || this.sizeValue;
    this.writer = HanziWriter.create(this.canvasTarget, this.charValue, {
      width: side,
      height: side,
      padding: 8,
      showCharacter: true,
      showOutline: true,
      strokeAnimationSpeed: 1,
      delayBetweenStrokes: 180,
      strokeColor: "#18181b",
      outlineColor: "#d4d4d8",
      drawingColor: "#10b981",
      charDataLoader: strokeData(this.urlValue),
      onLoadCharDataError: () => {},
    });
  }

  disconnect() {
    this.writer?.cancelQuiz();
    this.writer = null;
    this.canvasTarget.replaceChildren();
  }

  animate() {
    this.setStatus("");
    this.writer.animateCharacter();
  }

  quiz() {
    this.setStatus(this.statusTarget?.dataset.practicing || "");
    this.writer.quiz({
      leniency: 1.0,
      showHintAfterMisses: 3,
      onMistake: (data) =>
        this.setStatus(
          `✗ ${data.strokeNum + 1}/${this.totalStrokes(data, false)}`,
        ),
      onCorrectStroke: (data) =>
        this.setStatus(
          `${data.strokeNum + 1}/${this.totalStrokes(data, true)}`,
        ),
      onComplete: () => this.setStatus(this.statusTarget?.dataset.done || "✓"),
    });
  }

  totalStrokes(data, correct) {
    return data.strokeNum + data.strokesRemaining + (correct ? 1 : 0);
  }

  setStatus(text) {
    if (this.hasStatusTarget) this.statusTarget.textContent = text;
  }
}
