import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["link", "panel", "group"];
  static values = { all: Boolean, chosen: String };

  choose(event) {
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey)
      return;

    event.preventDefault();
    const { tool } = event.currentTarget.dataset;
    this.chosenValue = tool === this.chosenValue ? "" : tool;
  }

  chosenValueChanged(chosen) {
    this.linkTargets.forEach((link) => {
      if (link.dataset.tool === chosen)
        link.setAttribute("aria-current", "true");
      else link.removeAttribute("aria-current");
    });
    this.panelTargets.forEach((panel) => {
      panel.hidden = chosen ? panel.dataset.tool !== chosen : !this.allValue;
    });
    this.groupTargets.forEach((group) => {
      group.hidden = this.panelTargets
        .filter((panel) => group.contains(panel))
        .every((panel) => panel.hidden);
    });
  }
}
