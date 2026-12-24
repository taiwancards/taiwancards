import { Controller } from "@hotwired/stimulus";
import { startLandingMotion } from "lib/landing_motion";

export default class extends Controller {
  connect() {
    this.stop = startLandingMotion(this.element);
  }

  disconnect() {
    this.stop();
  }
}
