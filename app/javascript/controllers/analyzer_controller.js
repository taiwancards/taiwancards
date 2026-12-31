import { computePosition, flip, offset, shift } from "@floating-ui/dom";
import { Controller } from "@hotwired/stimulus";
import { applyAudioRate } from "lib/audio_rate";
import { csrfToken } from "lib/csrf";
import { escapeHtml } from "lib/html";
import { readingHtml } from "lib/mandarin_reading";
import { scrollBehavior } from "lib/motion";

const MARK = ["bg-amber-300/60", "dark:bg-amber-400/30"];
const SHEET_GAP = 12;

export default class extends Controller {
  static targets = ["popover", "panel", "panelEmpty", "panelBody", "word"];
  static values = {
    activateUrl: String,
    tokensUrl: String,
    add: String,
    added: String,
    parts: String,
    loginUrl: String,
    signIn: String,
  };

  connect() {
    this.outside = (e) => {
      if (
        !this.popoverTarget.contains(e.target) &&
        !e.target.closest("[data-analyzer-target=word], .place-name")
      )
        this.close();
    };
    this.onScroll = () => {
      if (!this.sheet) this.close();
    };
    document.addEventListener("click", this.outside);
    window.addEventListener("scroll", this.onScroll, true);
    this.escHandler = (e) => e.key === "Escape" && this.close();
    document.addEventListener("keydown", this.escHandler);
    if (this.tokensUrlValue) this.whenQuiet(() => this.loadTokens());
  }

  disconnect() {
    document.removeEventListener("click", this.outside);
    window.removeEventListener("scroll", this.onScroll, true);
    document.removeEventListener("keydown", this.escHandler);
    this.sound?.pause();
    this.sound = null;
  }

  async open(event) {
    const anchor = event.currentTarget;
    if (anchor.closest(".place-name")) return;
    const token = anchor.dataset.token
      ? JSON.parse(anchor.dataset.token)
      : await this.lookUp(anchor);
    if (token) this.present(event, anchor, this.render(token, anchor));
  }

  async lookUp(anchor) {
    this.asked = anchor;
    const tokens = await this.loadTokens();
    return this.asked === anchor && this.element.isConnected
      ? tokens?.[anchor.dataset.tokenKey]
      : null;
  }

  loadTokens() {
    this.tokens ??= fetch(this.tokensUrlValue)
      .then((response) => {
        if (!response.ok) throw new Error(response.status);
        return response.json();
      })
      .catch(() => {
        this.tokens = null;
        return null;
      });
    return this.tokens;
  }

  whenQuiet(task) {
    const wait = () =>
      window.requestIdleCallback
        ? window.requestIdleCallback(task)
        : setTimeout(() => task(), 200);
    if (document.readyState === "complete") wait();
    else window.addEventListener("load", wait, { once: true });
  }

  openPlace(event) {
    const anchor = event.currentTarget;
    this.present(event, anchor, this.renderPlace(anchor));
  }

  openPart(event) {
    const part = this.partsOf(this.marked)[event.params.index];
    const body = this.docked() ? this.panelBodyTarget : this.popoverTarget;
    body.innerHTML = this.render(JSON.parse(part.dataset.token), part);
  }

  present(event, anchor, content) {
    if (this.docked()) {
      if (event.type === "mouseenter") return;
      this.mark(anchor);
      this.panelEmptyTarget.hidden = true;
      this.panelBodyTarget.innerHTML = content;
      this.panelBodyTarget.classList.remove("hidden");
      return;
    }
    this.mark(anchor);
    this.popoverTarget.innerHTML = content;
    this.popoverTarget.classList.remove("hidden");

    if (this.narrow()) {
      this.sheet = true;
      Object.assign(this.popoverTarget.style, {
        left: "0.75rem",
        right: "0.75rem",
        bottom: "5.5rem",
        top: "auto",
        width: "auto",
        maxWidth: "none",
      });
      this.keepAboveSheet(anchor);
      return;
    }

    this.sheet = false;
    Object.assign(this.popoverTarget.style, {
      right: "",
      bottom: "",
      width: "",
      maxWidth: "",
    });
    void computePosition(anchor, this.popoverTarget, {
      placement: "top",
      strategy: "fixed",
      middleware: [offset(8), flip(), shift({ padding: 8 })],
    }).then(({ x, y }) => {
      Object.assign(this.popoverTarget.style, {
        left: `${x}px`,
        top: `${y}px`,
      });
    });
  }

  narrow() {
    return window.matchMedia("(max-width: 1023px)").matches;
  }

  keepAboveSheet(anchor) {
    const overlap =
      anchor.getBoundingClientRect().bottom +
      SHEET_GAP -
      this.popoverTarget.getBoundingClientRect().top;
    if (overlap > 0)
      window.scrollBy({ top: overlap, behavior: scrollBehavior() });
  }

  close() {
    this.sheet = false;
    this.popoverTarget.classList.add("hidden");
    if (!this.docked()) this.unmark();
  }

  docked() {
    return (
      this.hasPanelTarget && window.matchMedia("(min-width: 1024px)").matches
    );
  }

  mark(anchor) {
    this.unmark();
    this.marked = anchor;
    anchor.classList.add(...MARK);
  }

  unmark() {
    this.marked?.classList.remove(...MARK);
    this.marked = null;
  }

  play(event) {
    const url = event.currentTarget.dataset.url;
    if (!url) return;
    this.sound?.pause();
    this.sound = new Audio(url);
    applyAudioRate(this.sound);
    this.sound.play().catch(() => {});
  }

  async add(event) {
    const button = event.currentTarget;
    const body = new FormData();
    body.append("lexeme_id", button.dataset.lexemeId);
    const token = csrfToken();
    button.disabled = true;
    const response = await fetch(this.activateUrlValue, {
      method: "POST",
      body,
      headers: token ? { "X-CSRF-Token": token } : {},
    }).catch(() => null);
    if (!response?.ok) {
      button.disabled = false;
      return;
    }
    button.textContent = this.addedValue;
    this.markSaved(button.dataset.lexemeId);
  }

  markSaved(lexemeId) {
    this.wordTargets
      .filter((word) => word.dataset.lexemeId === lexemeId)
      .forEach((word) => {
        word.dataset.saved = "true";
        word.classList.add("word-saved");
      });
    this.dispatch("saved");
  }

  partsOf(place) {
    return [...place.querySelectorAll("[data-token]")];
  }

  renderReading({ zhuyin, pinyin }) {
    const symbols = zhuyin
      ? `<span class="zhuyin" lang="zh-TW">${readingHtml(zhuyin)}</span>`
      : "";
    const letters = pinyin
      ? `<span class="pinyin">${zhuyin ? "&nbsp;· " : ""}${readingHtml(pinyin)}</span>`
      : "";
    return `${symbols}${letters}`;
  }

  renderPlace(anchor) {
    const place = JSON.parse(anchor.dataset.place);
    const reading = this.renderReading(place);
    const parts = this.partsOf(anchor)
      .map((word, index) => {
        const token = JSON.parse(word.dataset.token);
        const meaning =
          token.meaning ||
          (token.chars || []).map((char) => char.meaning).join(" · ");
        return `<button type="button" data-action="analyzer#openPart:stop" data-analyzer-index-param="${index}" class="flex min-h-11 w-full items-center gap-2 text-left text-sm hover:text-primary mouse:min-h-8">
          <span lang="zh-TW" class="shrink-0 text-base font-medium">${escapeHtml(token.text)}</span>
          <span class="min-w-0 truncate text-muted-foreground">${meaning}</span>
        </button>`;
      })
      .join("");
    return `
      <a href="${escapeHtml(place.href)}" class="text-lg font-semibold text-primary hover:underline" lang="zh-TW">${escapeHtml(place.text)}</a>
      ${reading ? `<div class="mt-0.5 break-keep text-sm font-medium">${reading}</div>` : ""}
      <div class="mt-1 text-sm">${escapeHtml(place.line)}</div>
      <div class="mt-2 border-t border-border pt-2">
        <div class="text-xs text-muted-foreground">${escapeHtml(this.partsValue)}</div>
        ${parts}
      </div>
    `;
  }

  saveControl(token, anchor) {
    if (!token.lexemeId) return "";
    if (anchor.dataset.saved === "true") {
      return `<div class="mt-2 text-center text-xs text-muted-foreground">${escapeHtml(this.addedValue)}</div>`;
    }
    if (this.activateUrlValue) {
      return `<button type="button" data-action="analyzer#add" data-lexeme-id="${escapeHtml(token.lexemeId)}" class="mt-2 min-h-11 w-full rounded-md border border-border px-2 py-1 text-xs font-medium hover:bg-muted mouse:min-h-8">${escapeHtml(this.addValue)}</button>`;
    }
    if (this.loginUrlValue) {
      return `<a href="${escapeHtml(this.loginUrlValue)}" class="mt-2 flex min-h-11 items-center justify-center rounded-md border border-border px-2 py-1 text-xs font-medium hover:bg-muted mouse:min-h-8">${escapeHtml(this.signInValue)}</a>`;
    }
    return "";
  }

  render(token, anchor) {
    const reading = this.renderReading(token);
    const chars = (token.chars || [])
      .map(
        (
          c,
        ) => `<div class="grid grid-cols-[1.5rem_auto_1fr] items-baseline gap-x-2 gap-y-0.5 text-sm">
          <span lang="zh-TW" class="text-base">${escapeHtml(c.text)}</span>
          <span class="zhuyin whitespace-nowrap text-muted-foreground" lang="zh-TW">${readingHtml(c.zhuyin)}</span>
          <span class="min-w-0 break-words text-muted-foreground">${c.meaning}</span>
        </div>`,
      )
      .join("");
    const audio = token.audio
      ? `<button type="button" data-action="analyzer#play" data-url="${escapeHtml(token.audio)}" class="-my-2 -mr-2 flex size-11 shrink-0 items-center justify-center rounded-full text-muted-foreground hover:text-foreground">♪</button>`
      : "";
    const add = this.saveControl(token, anchor);
    const link = token.href
      ? `<a href="${escapeHtml(token.href)}" class="text-lg font-semibold text-primary hover:underline" lang="zh-TW">${escapeHtml(token.text)}</a>`
      : `<span class="text-lg font-semibold" lang="zh-TW">${escapeHtml(token.text)}</span>`;
    return `
      <div class="flex items-center justify-between gap-2">${link}${audio}</div>
      ${reading ? `<div class="mt-0.5 break-keep text-sm font-medium">${reading}</div>` : ""}
      ${token.pos ? `<div class="text-xs uppercase tracking-wide text-muted-foreground">${escapeHtml(token.pos)}</div>` : ""}
      ${token.meaning ? `<div class="mt-1 text-sm">${token.meaning}</div>` : ""}
      ${chars ? `<div class="mt-2 space-y-1 border-t border-border pt-2">${chars}</div>` : ""}
      ${add}
    `;
  }
}
