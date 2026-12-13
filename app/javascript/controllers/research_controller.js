import { Controller } from "@hotwired/stimulus";

const STORE = "tc-research";
const PAGE = 5;
const MARKABLE = [1, 2];
const LISTS = ["home_languages"];
const ALONE = "mandarin_only";
const MINOR = "under18";
const SOURCE = /^[A-Za-z0-9_-]{1,32}$/;
const NOTE_PAUSE = 600;
const FIRST_RETRY = 1000;
const LAST_RETRY = 30000;

export default class extends Controller {
  static targets = [
    "intro",
    "resume",
    "resumeNote",
    "annotate",
    "thanks",
    "done",
    "more",
    "moreError",
    "start",
    "startError",
    "minor",
    "verify",
    "verifyError",
    "progressText",
    "progressBar",
    "status",
    "cards",
    "previous",
    "next",
    "finish",
    "cardTemplate",
    "comment",
    "choice",
    "select",
    "contactForm",
    "contactName",
    "contactEmail",
    "contactCredit",
    "contactResults",
    "contactError",
    "contactSubmit",
    "contactSaved",
  ];

  static values = {
    edition: String,
    required: Array,
    copy: Object,
    siteKey: String,
    script: String,
    participantsUrl: String,
    batchUrl: String,
    ratingsUrl: String,
  };

  connect() {
    this.store = `${STORE}-${this.editionValue}`;
    this.queueKey = `${this.store}-queue`;
    this.state = this.read(this.store, {});
    this.state.background ||= {};
    this.state.answers ||= {};
    this.rememberSource();
    this.queue = this.read(this.queueKey, []);
    this.timers = {};
    this.retry = FIRST_RETRY;
    this.failed = false;

    this.wake = () => this.flush();
    this.leave = () => this.sendAll();
    this.hide = () => {
      if (document.visibilityState === "hidden") this.sendAll();
    };
    window.addEventListener("online", this.wake);
    window.addEventListener("pagehide", this.leave);
    document.addEventListener("visibilitychange", this.hide);

    this.renderChoices();
    this.opening();
    this.flush();
  }

  rememberSource() {
    const code = new URLSearchParams(location.search).get("c");
    if (this.state.token || !code || !SOURCE.test(code)) return;

    this.state.source = code;
    this.save();
  }

  disconnect() {
    window.removeEventListener("online", this.wake);
    window.removeEventListener("pagehide", this.leave);
    document.removeEventListener("visibilitychange", this.hide);
    Object.values(this.timers).forEach(clearTimeout);
    clearTimeout(this.retryTimer);
  }

  opening() {
    if (this.state.screen === "annotate" && this.state.batch) {
      const items = this.state.batch.items;
      this.resumeNoteTarget.textContent = this.say("resume_note", {
        batch: this.state.batch.number,
        done: this.answered(),
        total: items.length,
      });
      this.screen("resume");
    } else if (this.state.screen === "thanks") {
      this.showThanks();
    } else {
      this.showIntro();
    }
  }

  screen(name) {
    ["intro", "resume", "annotate", "thanks"].forEach((part) => {
      this[`${part}Target`].hidden = part !== name;
    });
  }

  showIntro() {
    this.state.screen = "intro";
    this.save();
    this.screen("intro");
    this.verifyTarget.hidden = Boolean(this.state.token);
    this.refreshStart();
    this.mountVerify();
  }

  choose(event) {
    const button = event.currentTarget;
    const field = button.dataset.field;
    const value = button.dataset.value;
    const current = this.state.background[field];

    if (LISTS.includes(field)) {
      let chosen = Array.isArray(current) ? [...current] : [];
      if (chosen.includes(value)) {
        chosen = chosen.filter((item) => item !== value);
      } else if (value === ALONE) {
        chosen = [value];
      } else {
        chosen = [...chosen.filter((item) => item !== ALONE), value];
      }
      this.answer(field, chosen.length ? chosen : null);
    } else {
      this.answer(field, current === value ? null : value);
    }
  }

  pick(event) {
    const select = event.currentTarget;
    this.answer(select.dataset.field, select.value || null);
  }

  answer(field, value) {
    if (value === null) {
      delete this.state.background[field];
    } else {
      this.state.background[field] = value;
    }
    this.save();
    this.renderChoices();
    this.refreshStart();
    if (this.state.token) {
      this.enqueue(`background:${field}`, "PATCH", this.participantUrl(), {
        background: { [field]: value },
      });
    }
  }

  renderChoices() {
    const background = this.state.background;
    this.choiceTargets.forEach((button) => {
      const chosen = background[button.dataset.field];
      const on = Array.isArray(chosen)
        ? chosen.includes(button.dataset.value)
        : chosen === button.dataset.value;
      button.setAttribute("aria-pressed", on ? "true" : "false");
    });
    this.selectTargets.forEach((select) => {
      select.value = background[select.dataset.field] || "";
    });
  }

  refreshStart() {
    const background = this.state.background;
    const minor = background.age === MINOR;
    const ready =
      this.requiredValue.every((field) => background[field]) &&
      !minor &&
      this.state.token;
    this.minorTarget.hidden = !minor;
    this.startTarget.disabled = !ready;
  }

  mountVerify() {
    if (this.state.token || this.widget !== undefined) return;

    this.widget = null;
    this.loadScript()
      .then(() => {
        this.widget = window.turnstile.render(this.verifyTarget, {
          sitekey: this.siteKeyValue,
          language: this.copyValue.turnstile_language,
          size: "flexible",
          callback: (token) => this.join(token),
          "error-callback": () => this.verifyFailed(),
        });
      })
      .catch(() => this.verifyFailed());
  }

  loadScript() {
    if (window.turnstile) return Promise.resolve();

    return new Promise((resolve, reject) => {
      const script = document.createElement("script");
      script.src = this.scriptValue;
      script.async = true;
      script.addEventListener("load", resolve);
      script.addEventListener("error", reject);
      document.head.append(script);
    });
  }

  async join(turnstile) {
    this.verifyErrorTarget.hidden = true;
    try {
      const response = await this.send("POST", this.participantsUrlValue, {
        turnstile,
        source: this.state.source || null,
        background: this.state.background,
      });
      if (!response.ok) throw new Error(String(response.status));

      const { token } = await response.json();
      this.state.token = token;
      this.save();
      this.verifyTarget.hidden = true;
      this.refreshStart();
      this.enqueue("background", "PATCH", this.participantUrl(), {
        background: this.state.background,
      });
    } catch {
      this.verifyFailed();
    }
  }

  verifyFailed() {
    this.verifyErrorTarget.hidden = false;
    if (window.turnstile && this.widget) window.turnstile.reset(this.widget);
  }

  async start() {
    this.startTarget.disabled = true;
    this.startErrorTarget.hidden = true;
    this.enqueue("consent", "PATCH", this.participantUrl(), { consent: true });
    const ok = await this.nextBatch();
    if (!ok) this.startErrorTarget.hidden = false;
    this.refreshStart();
  }

  async more() {
    this.moreTarget.disabled = true;
    this.moreErrorTarget.hidden = true;
    const ok = await this.nextBatch();
    if (!ok) this.moreErrorTarget.hidden = false;
    this.moreTarget.disabled = false;
  }

  async nextBatch() {
    await this.flush();
    if (this.queue.length) return false;

    let response;
    try {
      response = await fetch(
        `${this.batchUrlValue}?token=${encodeURIComponent(this.state.token)}`,
        { headers: { Accept: "application/json" } },
      );
    } catch {
      return false;
    }

    if (response.status === 404) {
      this.forget();
      return true;
    }
    if (!response.ok) return false;

    const { batch, items } = await response.json();
    if (!items.length) {
      this.state.screen = "thanks";
      this.state.exhausted = true;
      this.save();
      this.showThanks();
      return true;
    }

    this.state.batch = { number: batch, items };
    this.state.page = 0;
    this.state.answers = {};
    this.state.screen = "annotate";
    this.state.exhausted = false;
    this.save();
    this.showPage();
    return true;
  }

  forget() {
    this.state = { background: this.state.background, answers: {} };
    this.save();
    if (window.turnstile && this.widget) window.turnstile.remove(this.widget);
    this.widget = undefined;
    this.verifyTarget.replaceChildren();
    this.showIntro();
  }

  resume() {
    this.showPage();
  }

  showPage() {
    this.state.screen = "annotate";
    this.save();
    this.screen("annotate");

    const items = this.pageItems();
    this.cardsTarget.replaceChildren(...items.map((item) => this.card(item)));
    this.shownAt = Date.now();
    this.lastAnswerAt = 0;
    this.refreshProgress();

    const last = this.state.page >= this.pageCount() - 1;
    this.previousTarget.disabled = this.state.page === 0;
    this.nextTarget.hidden = last;
    this.finishTarget.hidden = !last;
    window.scrollTo({ top: 0 });
  }

  pageCount() {
    return Math.ceil(this.state.batch.items.length / PAGE);
  }

  pageItems() {
    const from = this.state.page * PAGE;
    return this.state.batch.items.slice(from, from + PAGE);
  }

  answered() {
    return this.state.batch.items.filter(
      (item) => this.state.answers[item.key]?.verdict,
    ).length;
  }

  refreshProgress() {
    const total = this.state.batch.items.length;
    const done = this.answered();
    this.progressTextTarget.textContent = this.say("progress", {
      page: this.state.page + 1,
      pages: this.pageCount(),
      done,
      total,
    });
    this.progressBarTarget.style.width = `${(done / total) * 100}%`;
  }

  card(item) {
    const card =
      this.cardTemplateTarget.content.firstElementChild.cloneNode(true);
    card.dataset.key = item.key;
    this.fillCard(card, item);
    const answer = this.state.answers[item.key];
    if (answer?.note) this.revealNote(card, answer.note);
    return card;
  }

  fillCard(card, item) {
    const answer = this.state.answers[item.key] || {};
    const markable = MARKABLE.includes(answer.verdict);
    const marks = answer.marks || [];
    const sentence = card.querySelector("[data-sentence]");

    sentence.replaceChildren(
      ...Array.from(item.text).map((char, index) => {
        if (!markable) {
          const span = document.createElement("span");
          span.textContent = char;
          return span;
        }

        const button = document.createElement("button");
        button.type = "button";
        button.textContent = char;
        button.dataset.index = index;
        button.dataset.action = "research#mark";
        const on = marks.includes(index);
        button.setAttribute("aria-pressed", on ? "true" : "false");
        button.className =
          "inline-flex size-11 items-center justify-center rounded-md align-middle hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring aria-pressed:bg-destructive/15 aria-pressed:text-destructive aria-pressed:underline aria-pressed:decoration-2 aria-pressed:underline-offset-4";
        return button;
      }),
    );

    card.querySelectorAll("[data-verdict]").forEach((button) => {
      const on = Number(button.dataset.verdict) === answer.verdict;
      button.setAttribute("aria-pressed", on ? "true" : "false");
    });
    card.querySelector("[data-hint]").hidden = !markable;
    this.refreshSaved(card);
  }

  refreshSaved(card) {
    const key = card.dataset.key;
    const answer = this.state.answers[key];
    const pending = this.queue.some((op) => op.id === `rating:${key}`);
    card.querySelector("[data-saved]").hidden = !answer?.verdict || pending;
  }

  cardOf(event) {
    const card = event.currentTarget.closest("[data-key]");
    const item = this.state.batch.items.find(
      (entry) => entry.key === card.dataset.key,
    );
    const answer = (this.state.answers[item.key] ||= {
      verdict: null,
      marks: [],
      note: "",
      elapsed_ms: null,
    });
    return { card, item, answer };
  }

  verdict(event) {
    const { card, item, answer } = this.cardOf(event);
    const chosen = Number(event.currentTarget.dataset.verdict);
    answer.verdict = answer.verdict === chosen ? null : chosen;

    if (answer.verdict && answer.elapsed_ms === null) {
      const now = Date.now();
      answer.elapsed_ms = now - Math.max(this.shownAt, this.lastAnswerAt);
      this.lastAnswerAt = now;
    }
    if (!MARKABLE.includes(answer.verdict)) answer.marks = [];

    this.save();
    this.saveRating(item.key);
    this.fillCard(card, item);
    this.refreshProgress();
  }

  mark(event) {
    const { card, item, answer } = this.cardOf(event);
    const index = Number(event.currentTarget.dataset.index);
    answer.marks = answer.marks.includes(index)
      ? answer.marks.filter((mark) => mark !== index)
      : [...answer.marks, index].sort((a, b) => a - b);

    this.save();
    this.saveRating(item.key);
    this.fillCard(card, item);
    card.querySelector(`[data-index="${index}"]`)?.focus();
  }

  openNote(event) {
    const card = event.currentTarget.closest("[data-key]");
    this.revealNote(card, this.state.answers[card.dataset.key]?.note || "");
    card.querySelector("[data-note]").focus();
  }

  revealNote(card, text) {
    const note = card.querySelector("[data-note]");
    note.value = text;
    note.hidden = false;
    card.querySelector("[data-note-toggle]").hidden = true;
  }

  noteInput(event) {
    const { item, answer } = this.cardOf(event);
    answer.note = event.currentTarget.value;
    this.save();
    clearTimeout(this.timers[item.key]);
    this.timers[item.key] = setTimeout(
      () => this.saveRating(item.key),
      NOTE_PAUSE,
    );
  }

  noteBlur(event) {
    const { item } = this.cardOf(event);
    if (!this.timers[item.key]) return;

    clearTimeout(this.timers[item.key]);
    delete this.timers[item.key];
    this.saveRating(item.key);
  }

  saveRating(key) {
    const answer = this.state.answers[key];
    this.enqueue(`rating:${key}`, "PUT", this.ratingsUrlValue, {
      token: this.state.token,
      key,
      verdict: answer.verdict,
      marks: answer.marks,
      note: answer.note,
      elapsed_ms: answer.elapsed_ms,
      batch: this.state.batch.number,
    });
  }

  previous() {
    if (this.state.page === 0) return;

    this.state.page -= 1;
    this.showPage();
  }

  next() {
    if (this.state.page >= this.pageCount() - 1) return;

    this.state.page += 1;
    this.showPage();
  }

  finish() {
    const number = this.state.batch.number;
    this.enqueue(`finish:${number}`, "POST", this.finishUrl(), {
      batch: number,
    });
    this.state.screen = "thanks";
    this.state.batch = null;
    this.state.answers = {};
    this.save();
    this.showThanks();
  }

  showThanks() {
    this.screen("thanks");
    this.doneTarget.hidden = !this.state.exhausted;
    this.moreTarget.hidden = Boolean(this.state.exhausted);
    this.commentTarget.value = this.state.comment || "";
    this.refreshContact();
    window.scrollTo({ top: 0 });
  }

  refreshContact() {
    const sent = Boolean(this.state.contactSent);
    this.contactFormTarget.hidden = sent;
    this.contactSavedTarget.hidden = !sent;
  }

  async contact(event) {
    event.preventDefault();
    const credit = this.contactCreditTarget.checked;
    const results = this.contactResultsTarget.checked;
    const name = this.contactNameTarget.value.trim();
    const email = this.contactEmailTarget.value.trim();
    const problem = this.contactCheck(credit, results, name, email);
    if (problem) return this.contactProblem(problem);

    this.contactSubmitTarget.disabled = true;
    this.contactErrorTarget.hidden = true;
    let status = 0;
    try {
      await this.flush();
      const response = await this.send("POST", this.contactUrl(), {
        contact: { name, email, credit, results },
      });
      status = response.status;
    } catch {
      status = 0;
    }
    this.contactSubmitTarget.disabled = false;

    if (status === 201 || status === 409) {
      this.state.contactSent = true;
      this.save();
      this.refreshContact();
    } else {
      this.contactProblem("contact_failed");
    }
  }

  contactCheck(credit, results, name, email) {
    if (!credit && !results) return "contact_pick";
    if (credit && !name) return "contact_name";
    if (results && (!email || !this.contactEmailTarget.checkValidity())) {
      return "contact_email";
    }
    return null;
  }

  contactProblem(key) {
    this.contactErrorTarget.textContent = this.say(key);
    this.contactErrorTarget.hidden = false;
  }

  commentInput() {
    this.state.comment = this.commentTarget.value;
    this.save();
    clearTimeout(this.timers.comment);
    this.timers.comment = setTimeout(() => this.saveComment(), NOTE_PAUSE);
  }

  commentBlur() {
    if (!this.timers.comment) return;

    clearTimeout(this.timers.comment);
    delete this.timers.comment;
    this.saveComment();
  }

  saveComment() {
    this.enqueue("comment", "PATCH", this.participantUrl(), {
      comment: this.state.comment || "",
    });
  }

  participantUrl() {
    return `${this.participantsUrlValue}/${encodeURIComponent(this.state.token)}`;
  }

  finishUrl() {
    return `${this.participantUrl()}/finish`;
  }

  contactUrl() {
    return `${this.participantUrl()}/contact`;
  }

  enqueue(id, method, url, body) {
    const serial = `${Date.now()}-${Math.random().toString(36).slice(2)}`;
    const op = { id, serial, method, url, body };
    const at = this.queue.findIndex((queued) => queued.id === id);
    if (at === -1) {
      this.queue.push(op);
    } else {
      this.queue[at] = op;
    }
    this.write(this.queueKey, this.queue);
    this.flush();
  }

  flush() {
    clearTimeout(this.retryTimer);
    this.flushing ||= this.drain().finally(() => {
      this.flushing = null;
    });
    return this.flushing;
  }

  async drain() {
    while (this.queue.length) {
      this.status("saving");
      const op = this.queue[0];
      let response;
      try {
        response = await this.send(op.method, op.url, op.body);
      } catch {
        response = null;
      }

      if (!response || response.status === 429 || response.status >= 500) {
        this.failed = true;
        this.status("offline");
        this.retryTimer = setTimeout(() => this.flush(), this.retry);
        this.retry = Math.min(this.retry * 2, LAST_RETRY);
        return;
      }

      this.queue = this.queue.filter((queued) => queued.serial !== op.serial);
      this.write(this.queueKey, this.queue);
      this.retry = FIRST_RETRY;
      this.failed = false;
      this.settled(op);
    }
    this.status("saved");
  }

  settled(op) {
    if (!op.id.startsWith("rating:")) return;

    const key = op.id.slice("rating:".length);
    const card = this.hasCardsTarget
      ? this.cardsTarget.querySelector(`[data-key="${CSS.escape(key)}"]`)
      : null;
    if (card) this.refreshSaved(card);
  }

  sendAll() {
    this.queue.forEach((op) => {
      this.send(op.method, op.url, op.body).catch(() => {});
    });
  }

  send(method, url, body) {
    return fetch(url, {
      method,
      headers: {
        "Content-Type": "application/json",
        Accept: "application/json",
      },
      body: JSON.stringify(body),
      keepalive: true,
      credentials: "same-origin",
    });
  }

  status(key) {
    const shown = this.say(key === "saving" && this.failed ? "offline" : key);
    this.statusTargets.forEach((node) => {
      node.textContent = shown;
    });
  }

  say(key, values = {}) {
    return (this.copyValue[key] || "").replace(/%\{(\w+)\}/g, (_, name) =>
      String(values[name] ?? ""),
    );
  }

  save() {
    this.write(this.store, this.state);
  }

  read(key, fallback) {
    try {
      return JSON.parse(localStorage.getItem(key)) || fallback;
    } catch {
      return fallback;
    }
  }

  write(key, value) {
    try {
      localStorage.setItem(key, JSON.stringify(value));
    } catch {}
  }
}
