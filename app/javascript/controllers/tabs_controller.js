import { Controller } from "@hotwired/stimulus";

const STEPS = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 };
const ACTIVE = ["bg-primary", "text-primary-foreground"];
const INACTIVE = ["text-muted-foreground"];

export default class extends Controller {
  static targets = ["tab", "panel", "list"];
  static classes = ["active", "inactive"];
  static values = {
    active: { type: String, default: "" },
    fragment: { type: Boolean, default: false },
  };

  connect() {
    const linked = this.linked();
    if (linked) this.activeValue = linked;
    if (!this.activeValue && this.tabTargets.length > 0) {
      this.activeValue = this.tabTargets[0].dataset.tabName;
    }
    this.listTargets.forEach((list) => (list.hidden = false));
    this.element.dataset.tabsReady = "";
    this.render();
  }

  select(event) {
    event.preventDefault();
    this.show(event.currentTarget.dataset.tabName);
  }

  jump(event) {
    event.preventDefault();
    const name = event.currentTarget.dataset.tabName;
    this.show(name);
    this.listTargets[0]?.scrollIntoView({ block: "start" });
    this.tabTargets
      .find((tab) => tab.dataset.tabName === name)
      ?.focus({ preventScroll: true });
  }

  follow() {
    const linked = this.linked();
    if (!linked || linked === this.activeValue) return;
    this.activeValue = linked;
    this.render();
  }

  move(event) {
    const tabs = this.tabTargets;
    const current = tabs.indexOf(event.currentTarget);
    let next = null;
    if (event.key in STEPS) {
      next = (current + STEPS[event.key] + tabs.length) % tabs.length;
    } else if (event.key === "Home") {
      next = 0;
    } else if (event.key === "End") {
      next = tabs.length - 1;
    }
    if (next === null) return;
    event.preventDefault();
    this.show(tabs[next].dataset.tabName);
    tabs[next].focus();
  }

  show(name) {
    this.activeValue = name;
    this.render();
    this.remember();
    this.dispatch("change", { detail: { name } });
  }

  remember() {
    if (!this.fragmentValue) return;
    const url = new URL(window.location.href);
    url.hash = this.activeValue;
    window.history.replaceState(window.history.state, "", url);
  }

  linked() {
    if (!this.fragmentValue) return null;
    const name = decodeURIComponent(window.location.hash.slice(1));
    if (!name) return null;
    if (this.tabTargets.some((tab) => tab.dataset.tabName === name)) {
      return name;
    }
    const holder = this.panelTargets.find((panel) =>
      panel.querySelector(`#${CSS.escape(name)}`),
    );
    return holder ? holder.dataset.tabName : null;
  }

  render() {
    const active = this.hasActiveClass ? this.activeClasses : ACTIVE;
    const inactive = this.hasInactiveClass ? this.inactiveClasses : INACTIVE;
    this.tabTargets.forEach((tab) => {
      const selected = tab.dataset.tabName === this.activeValue;
      tab.setAttribute("aria-selected", selected);
      tab.tabIndex = selected ? 0 : -1;
      inactive.forEach((name) => tab.classList.toggle(name, !selected));
      active.forEach((name) => tab.classList.toggle(name, selected));
    });
    this.panelTargets.forEach((panel) => {
      panel.classList.toggle(
        "hidden",
        panel.dataset.tabName !== this.activeValue,
      );
    });
  }
}
