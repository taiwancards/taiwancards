import { Controller } from "@hotwired/stimulus";
import { positionKey, typingElsewhere } from "lib/hotkeys";

export default class extends Controller {
  static values = { key: String };

  press(event) {
    if (event.repeat || typingElsewhere(event)) return;

    if (positionKey(event) === this.keyValue) this.element.click();
  }
}
