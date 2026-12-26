import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  connect() {
    const covered = Number.parseFloat(
      getComputedStyle(this.element).scrollMarginTop,
    );
    if (this.element.getBoundingClientRect().top < covered)
      this.element.scrollIntoView({ block: "start" });
  }
}
