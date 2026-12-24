import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["button", "frame"];
  static values = { url: String, title: String };

  open() {
    const frame = document.createElement("iframe");
    frame.title = this.titleValue;
    frame.className = "block aspect-video w-full";
    frame.allow = "encrypted-media; fullscreen; picture-in-picture";
    frame.referrerPolicy = "strict-origin-when-cross-origin";
    frame.src = this.urlValue;

    this.frameTarget.replaceChildren(frame);
    this.frameTarget.hidden = false;
    this.buttonTarget.hidden = true;
    frame.focus();
  }

  close() {
    this.frameTarget.replaceChildren();
    this.frameTarget.hidden = true;
    this.buttonTarget.hidden = false;
  }
}
