import { Controller } from "@hotwired/stimulus";
import { largestCell } from "lib/brush_size";

export default class extends Controller {
  static targets = ["length", "result"];
  static values = { factor: Number };

  connect() {
    this.update();
  }

  update() {
    const millimeters = (result) => Number(result.dataset.millimeters);
    const cell = largestCell(
      this.lengthTarget.value,
      this.factorValue,
      this.resultTargets.map(millimeters),
    );
    this.resultTargets.forEach(
      (result) => (result.hidden = millimeters(result) !== cell),
    );
  }
}
