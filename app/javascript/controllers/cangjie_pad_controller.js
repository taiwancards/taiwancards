import { Controller } from "@hotwired/stimulus";
import { digitFor, letterFor, markFor, PUNCTUATION } from "lib/cangjie_keys";
import { element } from "lib/cangjie_tasks";
import { activatesFocus, typingElsewhere } from "lib/hotkeys";
import { scrollBehavior } from "lib/motion";
import { QuickPress } from "lib/quick_press";

const INLINE = "(min-width: 64rem) and (hover: hover) and (pointer: fine)";
const SURFACE = "cangjie-tasks";
const EDGE = 8;
const FLASH = 150;

export default class extends Controller {
  static targets = [
    "home",
    "pad",
    "strip",
    "key",
    "marks",
    "space",
    "erase",
    "next",
  ];

  connect() {
    this.quick = new QuickPress();
    this.inline = window.matchMedia(INLINE);
    this.place = this.place.bind(this);
    this.inline.addEventListener("change", this.place);
    this.refresh();
  }

  disconnect() {
    this.inline.removeEventListener("change", this.place);
  }

  attach({ detail: { surface } }) {
    this.surface = surface;
    this.folded = false;
    this.place();
    if (!surface.typing) return;
    if (!this.engaged()) surface.stageTarget.focus({ preventScroll: true });
    this.reveal();
  }

  update({ target }) {
    this.refresh();
    if (target === this.surface?.element && !this.surface.typing) this.reveal();
  }

  park() {
    this.surface = null;
    this.place();
  }

  fold() {
    this.folded = true;
    this.refresh();
  }

  place() {
    const slot =
      this.inline.matches && this.surface?.hasSlotTarget
        ? this.surface.slotTarget
        : this.homeTarget;
    if (this.padTarget.parentElement !== slot) slot.append(this.padTarget);
    this.refresh();
  }

  refresh() {
    const surface = this.surface;
    const typing = Boolean(surface?.typing);
    const open = this.inline.matches
      ? Boolean(surface?.hasSlotTarget)
      : typing && !this.folded;
    this.padTarget.toggleAttribute("data-open", open);
    this.padTarget.toggleAttribute("data-idle", !typing);
    this.nextTarget.disabled = surface?.phase !== "settled";
    this.paintStrip(surface);
  }

  paintStrip(surface) {
    const candidates = surface?.candidates || [];
    const marks = !candidates.length && (this.marking || surface?.wantsMark);
    this.marksTarget.setAttribute("aria-pressed", String(Boolean(marks)));

    if (candidates.length > 1)
      this.stripTarget.replaceChildren(
        ...candidates.map((char, at) => this.candidate(char, at)),
      );
    else if (marks)
      this.stripTarget.replaceChildren(
        ...PUNCTUATION.map((mark) => this.mark(mark)),
      );
    else this.stripTarget.replaceChildren();
  }

  candidate(char, at) {
    const button = this.stripButton("cangjie-pad#choose", [
      element("span", "text-xs text-muted-foreground", String(at + 1)),
      char,
    ]);
    button.dataset.place = at;
    return button;
  }

  mark(mark) {
    const button = this.stripButton("cangjie-pad#punctuate", mark);
    button.dataset.mark = mark;
    return button;
  }

  stripButton(action, content) {
    const button = element("button", "cj-strip-button", content);
    button.type = "button";
    button.tabIndex = -1;
    button.lang = "zh-TW";
    button.dataset.action = action;
    return button;
  }

  hold(event) {
    this.quick.hold(event, (button) => this.run(button));
  }

  quiet(event) {
    this.quick.quiet(event);
  }

  tap(event) {
    this.quick.tap(event, (button) => this.run(button));
  }

  run(button) {
    const surface = this.surface;
    if (!surface) return;

    if (button === this.spaceTarget) surface.commit(0);
    else if (button === this.eraseTarget) surface.erase();
    else surface.press(button.dataset.key);
    this.reveal();
  }

  choose(event) {
    this.commit(Number(event.currentTarget.dataset.place));
  }

  commit(at) {
    this.surface?.commit(at);
    this.reveal();
  }

  punctuate(event) {
    this.surface?.punctuate(event.currentTarget.dataset.mark);
    this.reveal();
  }

  toggleMarks() {
    this.marking = !this.marking;
    this.refresh();
  }

  next() {
    this.surface?.next();
    this.reveal();
  }

  keydown(event) {
    if (event.isComposing || typingElsewhere(event)) return;

    if (event.key === "Enter") return this.enter(event);
    if (event.key === "Escape") return this.escape();
    if (event.key === "Backspace") return this.backspace(event);
    if (event.repeat) return;
    if (event.key === " ") return this.space(event);

    const mark = markFor(event);
    if (mark) return this.typeMark(event, mark);
    const digit = digitFor(event);
    if (digit) return this.typeDigit(event, digit);
    const letter = letterFor(event);
    if (letter) this.typeLetter(event, letter);
  }

  enter(event) {
    if (activatesFocus(event) || this.surface?.phase !== "settled") return;
    event.preventDefault();
    this.next();
  }

  escape() {
    if (!this.surface) return;
    if (this.surface.typed) while (this.surface.typed) this.surface.erase();
    else this.fold();
  }

  backspace(event) {
    if (!this.surface?.typed) return;
    event.preventDefault();
    this.surface.erase();
  }

  space(event) {
    const surface = this.surface;
    if (surface?.typed) {
      event.preventDefault();
      surface.commit(0);
      this.flash(this.spaceTarget);
      this.reveal();
    } else if (!activatesFocus(event) && this.engaged()) event.preventDefault();
  }

  typeMark(event, mark) {
    if (!this.surface?.typing || !this.visible(this.surface.element)) return;
    event.preventDefault();
    this.surface.punctuate(mark);
    this.reveal();
  }

  typeDigit(event, digit) {
    const surface = this.target();
    if (!surface || surface.phase !== "asking") return;
    if (!surface.typing) {
      event.preventDefault();
      surface.choose(digit - 1);
      return this.reveal();
    }
    if (surface.candidates.length < digit) return;
    event.preventDefault();
    this.commit(digit - 1);
  }

  typeLetter(event, letter) {
    const surface = this.target();
    if (!surface?.typing) return;
    event.preventDefault();
    if (surface !== this.surface) surface.activate();
    this.padTarget.toggleAttribute("data-compact", !this.inline.matches);
    surface.press(letter);
    this.flash(this.keyTargets.find((key) => key.dataset.key === letter));
    this.reveal();
  }

  flash(key) {
    if (!key) return;
    key.dataset.lit = "true";
    setTimeout(() => delete key.dataset.lit, FLASH);
  }

  engaged() {
    return Boolean(this.surface?.element.contains(document.activeElement));
  }

  target() {
    const live = (surface) =>
      surface?.open && this.visible(surface.stageTarget);
    if (live(this.surface)) return this.surface;
    return this.surfaces().find(live) || null;
  }

  surfaces() {
    return [
      ...this.element.querySelectorAll(`[data-controller~="${SURFACE}"]`),
    ].map((node) =>
      this.application.getControllerForElementAndIdentifier(node, SURFACE),
    );
  }

  visible(node) {
    const box = node.getBoundingClientRect();
    return (
      box.height > 0 &&
      box.bottom > this.ceiling() &&
      box.top < window.innerHeight
    );
  }

  reveal() {
    if (!this.surface?.open && this.surface?.phase !== "finished") return;

    const { stageTarget, visualTarget, feedbackTarget } = this.surface;
    const docked =
      !this.inline.matches && this.padTarget.hasAttribute("data-open");
    const anchor = this.inline.matches
      ? stageTarget
      : visualTarget.querySelector(".cj-aid") || visualTarget;
    const last = feedbackTarget.childElementCount
      ? feedbackTarget
      : stageTarget;
    const floor =
      window.innerHeight - (docked ? this.padTarget.offsetHeight : 0) - EDGE;
    const over = last.getBoundingClientRect().bottom - floor;
    const room = anchor.getBoundingClientRect().top - this.ceiling() - EDGE;
    const shift = Math.min(Math.max(over, 0), room);
    if (Math.abs(shift) > 1)
      window.scrollBy({ top: shift, behavior: scrollBehavior() });
  }

  ceiling() {
    const header = document.querySelector("body > header");
    return header ? header.getBoundingClientRect().bottom : 0;
  }
}
