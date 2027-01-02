import { Controller } from "@hotwired/stimulus";
import { pauseVerdict } from "lib/pauses";

const VERDICTS = ["is-right", "is-missed", "is-extra"];

export default class extends Controller {
  static targets = ["char", "verdict", "legend"];
  static values = { result: String, extra: String };

  toggle(event) {
    this.clear();
    const char = event.currentTarget;
    char.setAttribute("aria-pressed", String(!this.pressed(char)));
  }

  check() {
    this.clear();
    const answer = this.charTargets.map(
      (char) => char.dataset.pause === "true",
    );
    const placed = this.charTargets.map((char) => this.pressed(char));
    this.charTargets.forEach((char, index) => {
      if (answer[index])
        char.classList.add(placed[index] ? "is-right" : "is-missed");
      else if (placed[index]) char.classList.add("is-extra");
    });
    this.legendTarget.hidden = false;
    const { total, found, extra } = pauseVerdict(answer, placed);
    this.verdictTarget.textContent = [
      this.resultValue.replace("%{found}", found).replace("%{total}", total),
      extra > 0 ? this.extraValue.replace("%{extra}", extra) : "",
    ]
      .filter(Boolean)
      .join(" ");
  }

  reset() {
    this.clear();
    this.charTargets.forEach((char) => {
      char.setAttribute("aria-pressed", "false");
    });
  }

  pressed(char) {
    return char.getAttribute("aria-pressed") === "true";
  }

  clear() {
    this.legendTarget.hidden = true;
    this.verdictTarget.textContent = "";
    this.charTargets.forEach((char) => {
      char.classList.remove(...VERDICTS);
    });
  }
}
