import { Controller } from "@hotwired/stimulus";

const PLATFORMS = [
  ["android", /Android/],
  ["ios", /iPhone|iPad|iPod/],
  ["chromeos", /CrOS/],
  ["windows", /Windows/],
  ["macos", /Macintosh/],
  ["linux", /Linux/],
];

export default class extends Controller {
  static targets = ["tab", "device"];

  connect() {
    const own = this.own();
    if (this.tabTargets.some((tab) => tab.dataset.platform === own))
      this.show(own);
  }

  pick(event) {
    this.show(event.currentTarget.dataset.platform);
  }

  show(platform) {
    this.tabTargets.forEach((tab) =>
      tab.setAttribute(
        "aria-pressed",
        String(tab.dataset.platform === platform),
      ),
    );
    this.deviceTargets.forEach((device) =>
      device.toggleAttribute("data-open", device.dataset.platform === platform),
    );
  }

  own() {
    const [name] = PLATFORMS.find(([, pattern]) =>
      pattern.test(navigator.userAgent),
    ) || [null];
    return name === "macos" && navigator.maxTouchPoints > 1 ? "ios" : name;
  }
}
