import { Controller } from "@hotwired/stimulus";

const KEY = "han-font";
const FACES = "han-sans-faces";

export default class extends Controller {
  static values = { kaiLabel: String, sansLabel: String, facesUrl: String };

  connect() {
    this.reflect();
  }

  toggle() {
    const sans = document.documentElement.classList.toggle("han-sans");
    if (sans) this.loadFaces();

    try {
      if (sans) localStorage.setItem(KEY, "sans");
      else localStorage.removeItem(KEY);
    } catch (error) {}

    this.reflect();
  }

  loadFaces() {
    if (document.getElementById(FACES)) return;

    const link = document.createElement("link");
    link.id = FACES;
    link.rel = "stylesheet";
    link.href = this.facesUrlValue;
    document.head.appendChild(link);
  }

  reflect() {
    const sans = document.documentElement.classList.contains("han-sans");
    const label = sans ? this.sansLabelValue : this.kaiLabelValue;

    this.element.setAttribute("aria-label", label);
    this.element.setAttribute("title", label);
  }
}
