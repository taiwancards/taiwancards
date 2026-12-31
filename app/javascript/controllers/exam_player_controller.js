import { Controller } from "@hotwired/stimulus";
import { applyAudioRate } from "lib/audio_rate";
import { drainOutbox, postResult } from "lib/exam_outbox";
import {
  attemptKey,
  best,
  clock,
  groupsOf,
  history,
  keepPending,
  listeningSchedule,
  mark,
  nextClipAfter,
  partTitle,
  queueResult,
  readStore,
  remember,
  resumeIndex,
  resumeOffset,
  scaled,
  secondsLeft,
  stepMark,
  takePending,
  withEdition,
  writeStore,
} from "lib/exam_paper";

const RATE_CHANGED = "audio-rate:changed";
const STALL_MS = 20000;
const LOADING_NOTICE_MS = 800;
const SAVE_EVERY_MS = 1000;
const PAGE_SCALE = 96 / 200;
const ZOOMED = ["w-[200%]", "max-w-none"];
const MANDARIN_RUN =
  /([\p{Script=Han}\u3000-\u303f\uff01-\uff0f\uff1a-\uff20\u2026\u2014]+(?:[\s(（A-D)）]*[\p{Script=Han}\u3000-\u303f\uff01-\uff0f\uff1a-\uff20\u2026\u2014]+)*)/u;

function h(tag, props = {}, ...children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(props)) {
    if (value === null || value === undefined || value === false) continue;
    if (key === "class") node.className = value;
    else if (key === "text") node.textContent = value;
    else if (key.startsWith("on")) node.addEventListener(key.slice(2), value);
    else node.setAttribute(key, value === true ? "" : value);
  }
  for (const child of children.flat(Number.POSITIVE_INFINITY))
    if (child !== null && child !== undefined && child !== false)
      node.append(child);
  return node;
}

const encodePath = (path) =>
  String(path).split("/").map(encodeURIComponent).join("/");

export default class extends Controller {
  static targets = [
    "loading",
    "ready",
    "failed",
    "setup",
    "resume",
    "resumeNote",
    "adaptive",
    "history",
    "stage",
    "result",
    "zoom",
    "zoomFrame",
    "handover",
  ];

  static values = {
    bundle: String,
    media: String,
    slug: String,
    record: String,
    account: String,
    save: String,
    index: String,
    locale: String,
    thresholds: Array,
    mock: { type: Boolean, default: true },
    strings: Object,
  };

  connect() {
    this.player = new Audio();
    this.preloader = new Audio();
    this.preloader.preload = "auto";
    this.rateHandler = () => this.practiceRate();
    this.leaveHandler = () => this.save();
    this.visibilityHandler = () => this.visibilityChanged();
    this.onlineHandler = () => this.sendQueued();
    this.flow = "idle";
    this.introOpen = new Map();
    this.warmed = new Set();
    document.addEventListener(RATE_CHANGED, this.rateHandler);
    window.addEventListener("pagehide", this.leaveHandler);
    document.addEventListener("visibilitychange", this.visibilityHandler);
    window.addEventListener("online", this.onlineHandler);
    for (const node of [this.stageTarget, this.resultTarget]) {
      node.replaceChildren();
      this.toggle(node, false);
    }
    this.renderHistory();
    void this.handOver();
    void this.sendQueued();
    void this.load();
  }

  disconnect() {
    document.removeEventListener(RATE_CHANGED, this.rateHandler);
    window.removeEventListener("pagehide", this.leaveHandler);
    document.removeEventListener("visibilitychange", this.visibilityHandler);
    window.removeEventListener("online", this.onlineHandler);
    this.save();
    this.halt();
    clearInterval(this.ticker);
    this.releaseWakeLock();
  }

  t(key, vars = {}) {
    const text = this.stringsValue[key] ?? key;
    return text.replace(/%\{(\w+)\}/g, (_, name) => vars[name] ?? "");
  }

  levelName(name) {
    const match = /^(Level|Novice) (\d)$/.exec(name || "");
    if (!match) return name;
    return this.t(match[1] === "Level" ? "level_n" : "novice_n", {
      n: match[2],
    });
  }

  ready(loaded) {
    this.toggle(this.loadingTarget, !loaded);
    this.toggle(this.readyTarget, loaded);
    const button = this.setupTarget.querySelector("[data-exam-start]");
    if (button) button.disabled = !loaded;
  }

  async load() {
    this.ready(false);
    this.toggle(this.failedTarget, false);
    this.toggle(this.setupTarget, true);
    try {
      const address = new URL(this.bundleValue, window.location.href);
      const response = await fetch(address, {
        headers: { Accept: "application/json" },
      });
      if (!response.ok) throw new Error(String(response.status));
      this.bundle = withEdition(await response.json(), this.localeValue);
      this.publishedLevels =
        Boolean(this.bundle.scale) &&
        !this.bundle.scale.thresholds?.length &&
        this.thresholdsValue.length > 0;
      if (this.publishedLevels)
        this.bundle.scale.thresholds = this.thresholdsValue;
      this.address = address;
      this.digest = address.searchParams.get("v") || "";
      this.groups = groupsOf(this.bundle);
      this.listening = this.bundle.skill === "listening";
      this.ready(true);
      this.offerResume();
    } catch {
      this.toggle(this.setupTarget, false);
      this.toggle(this.failedTarget, true);
    }
  }

  retry() {
    void this.load();
  }

  toggle(node, visible) {
    node.hidden = !visible;
  }

  saved() {
    const state = readStore(attemptKey(this.slugValue));
    if (!state || state.digest !== this.digest || state.finished) return null;
    return state;
  }

  offerResume() {
    const state = this.saved();
    this.toggle(this.resumeTarget, Boolean(state));
    if (!state) return;
    this.resumeNoteTarget.textContent = this.t("resume_note", {
      count: Object.keys(state.answers).length,
      total: this.bundle.count,
      mode: this.modeLabel(state),
    });
  }

  modeLabel(state) {
    if (state.mode === "practice") return this.t("practice");
    return state.adaptive ? this.t("adaptive") : this.t("exam");
  }

  start(event) {
    event.preventDefault();
    if (!this.bundle) return;
    const form = event.target.closest("form") || this.setupTarget;
    const mode = form.querySelector("input[name=mode]:checked")?.value;
    const adaptive =
      this.listening &&
      mode === "exam" &&
      this.hasAdaptiveTarget &&
      this.adaptiveTarget.checked;
    if (mode === "exam" && !this.timed()) return;
    const now = Date.now();
    this.schedule = null;
    this.state = {
      digest: this.digest,
      mode: mode === "exam" ? "exam" : "practice",
      adaptive: Boolean(adaptive),
      startedAt: now,
      deadline:
        mode === "exam" && !this.listening
          ? now + Number(this.bundle.minutes) * 60000
          : null,
      answers: {},
      revealed: [],
      locked: [],
      view: 0,
      cursor: null,
      confirming: false,
      finished: false,
    };
    this.begin(0);
  }

  timed() {
    return this.listening || Number(this.bundle.minutes) > 0;
  }

  resume(event) {
    event.preventDefault();
    const state = this.saved();
    if (!state) return this.offerResume();
    this.schedule = null;
    this.state = { ...state, confirming: false };
    if (!this.examListening()) return this.begin(0);
    const steps = this.steps();
    const index = resumeIndex(steps, state.cursor?.mark);
    this.begin(index, resumeOffset(steps[index], state.cursor));
  }

  discard(event) {
    event.preventDefault();
    writeStore(attemptKey(this.slugValue), null);
    this.offerResume();
  }

  examListening() {
    return this.listening && this.state?.mode === "exam";
  }

  steps() {
    this.schedule ||= listeningSchedule(this.bundle, {
      adaptive: this.state.adaptive,
    });
    return this.schedule;
  }

  begin(stepIndex, from = 0) {
    this.unlockAudio();
    this.toggle(this.setupTarget, false);
    this.toggle(this.resultTarget, false);
    this.toggle(this.stageTarget, true);
    this.save();
    this.renderStage();
    this.stageTarget.scrollIntoView({ block: "start" });

    if (this.examListening()) {
      void this.holdWakeLock();
      void this.runFrom(stepIndex, from);
    } else if (this.state.deadline) {
      this.ticker = setInterval(() => this.tick(), 1000);
      this.tick();
    }
  }

  unlockAudio() {
    this.player.muted = true;
    this.player.src = SILENCE;
    this.player.play().catch(() => {});
    this.player.pause();
    this.player.muted = false;
  }

  async holdWakeLock() {
    try {
      this.wakeLock = await navigator.wakeLock?.request("screen");
    } catch {}
  }

  releaseWakeLock() {
    this.wakeLock?.release?.().catch(() => {});
    this.wakeLock = null;
  }

  save() {
    if (!this.state || this.state.finished) return;
    this.savedAt = Date.now();
    writeStore(attemptKey(this.slugValue), this.state);
  }

  saveSoon() {
    if (Date.now() - (this.savedAt || 0) >= SAVE_EVERY_MS) this.save();
  }

  visibilityChanged() {
    if (document.visibilityState === "hidden") {
      this.save();
      return;
    }
    if (this.run && this.examListening() && !this.state.finished) {
      void this.holdWakeLock();
      this.clip?.check();
    }
  }

  setFlow(flow) {
    if (this.flow === flow) return;
    this.flow = flow;
    this.flowSince = Date.now();
    this.renderStatus();
  }

  tick() {
    const left = secondsLeft(this.state.deadline);
    this.paintClock();
    if (left <= 0) this.finish();
  }

  clipUrl(path) {
    return `${this.mediaValue}${encodePath(path)}`;
  }

  imageUrl(path) {
    const url = new URL(path, this.address);
    if (this.digest) url.searchParams.set("v", this.digest);
    return url.toString();
  }

  preload(name) {
    if (!name) return;
    const url = this.clipUrl(name);
    if (this.preloaded === url) return;
    this.preloaded = url;
    this.preloader.src = url;
    this.preloader.load();
  }

  playClip(name) {
    return new Promise((resolve) => {
      const sound = this.player;
      const done = () => {
        sound.removeEventListener("ended", done);
        sound.removeEventListener("error", done);
        this.finishClip = null;
        resolve();
      };
      this.finishClip = done;
      sound.addEventListener("ended", done);
      sound.addEventListener("error", done);
      sound.src = this.clipUrl(name);
      applyAudioRate(sound);
      sound.play().catch(done);
    });
  }

  examClip(name, from) {
    return new Promise((resolve) => {
      const sound = this.player;
      const url = this.clipUrl(name);
      let position = from;
      let settled = false;
      let progressAt = Date.now();
      const fail = () => {
        if (this.clip !== control) return;
        sound.pause();
        this.setFlow("failed");
      };
      const attempt = () => {
        progressAt = Date.now();
        this.setFlow("loading");
        sound.play().catch((error) => {
          if (this.clip !== control || error?.name === "AbortError") return;
          if (error?.name === "NotAllowedError") this.setFlow("interrupted");
          else fail();
        });
      };
      const load = () => {
        settled = false;
        sound.src = url;
        sound.defaultPlaybackRate = 1;
        sound.playbackRate = 1;
        if (position > 0) sound.currentTime = position;
        attempt();
      };
      const seek = () => {
        if (position > 0 && sound.currentTime < position - 0.25)
          sound.currentTime = position;
      };
      const listeners = {
        loadedmetadata: seek,
        playing: () => {
          seek();
          settled = true;
          progressAt = Date.now();
          this.setFlow("playing");
        },
        waiting: () => {
          if (this.flow === "playing") this.setFlow("loading");
        },
        timeupdate: () => {
          if (!settled || sound.seeking) return;
          if (sound.currentTime !== position) {
            if (sound.currentTime > position) progressAt = Date.now();
            position = sound.currentTime;
          }
          if (this.state?.cursor) this.state.cursor.at = position;
          this.saveSoon();
          this.refreshStatus();
        },
        pause: () => {
          if (!sound.ended && this.flow === "playing")
            this.setFlow("interrupted");
        },
        ended: () => finish("ended"),
        error: fail,
      };
      const finish = (outcome) => {
        for (const [type, listener] of Object.entries(listeners))
          sound.removeEventListener(type, listener);
        clearInterval(this.watchdog);
        if (this.clip === control) this.clip = null;
        resolve(outcome);
      };
      const control = {
        retry: load,
        resume: load,
        stop: () => finish("halted"),
        check: () => {
          if (this.flow === "playing" && sound.paused && !sound.ended)
            this.setFlow("interrupted");
          else if (
            (this.flow === "loading" || this.flow === "playing") &&
            Date.now() - progressAt > STALL_MS
          )
            fail();
          else this.refreshStatus();
        },
      };
      this.clip = control;
      for (const [type, listener] of Object.entries(listeners))
        sound.addEventListener(type, listener);
      this.watchdog = setInterval(() => control.check(), 1000);
      load();
    });
  }

  retryClip() {
    this.clip?.retry();
  }

  continueClip() {
    this.clip?.resume();
  }

  halt() {
    this.run = null;
    this.clip?.stop();
    this.player.pause();
    this.finishClip?.();
    clearInterval(this.waiter);
    this.waitDone?.();
    if (this.flow !== "idle") this.flow = "idle";
  }

  wait(seconds, from = 0) {
    return new Promise((resolve) => {
      const until = Date.now() + Math.max(0, seconds - from) * 1000;
      this.waitDone = () => {
        clearInterval(this.waiter);
        this.waitDone = null;
        resolve();
      };
      const update = () => {
        this.remaining = secondsLeft(until);
        if (this.state?.cursor)
          this.state.cursor.at = Math.max(
            0,
            seconds - (until - Date.now()) / 1000,
          );
        this.saveSoon();
        this.renderStatus();
        if (this.remaining <= 0) this.waitDone?.();
      };
      this.setFlow("waiting");
      this.waiter = setInterval(update, 250);
      update();
    });
  }

  async runFrom(index, from = 0) {
    const run = {};
    this.run = run;
    const steps = this.steps();
    for (let i = index; i < steps.length; i += 1) {
      if (this.run !== run) return;
      const step = steps[i];
      const offset = i === index ? from : 0;
      this.state.cursor = {
        mark: stepMark(step),
        clip: step.clip ?? null,
        at: offset,
      };
      this.save();
      const spoken = this.speaking;
      this.current = step;
      this.remaining = null;
      this.speaking = this.itemSpoken(step);
      this.follow(step);
      if (spoken !== this.speaking && step.group === this.state.view)
        this.paintSpeaking();
      this.renderStatus();
      if (step.kind === "clip") {
        this.preload(nextClipAfter(steps, i));
        if ((await this.examClip(step.clip, offset)) === "halted") return;
      } else if (step.kind === "pause" || step.kind === "answer") {
        await this.wait(step.seconds, offset);
      } else if (step.kind === "lock") {
        if (!this.state.locked.includes(step.group))
          this.state.locked.push(step.group);
        this.save();
        this.renderGroup();
      }
    }
    if (this.run === run) {
      this.flow = "idle";
      this.finish();
    }
  }

  itemSpoken(step) {
    if (step.kind !== "clip" || step.group === null) return null;
    const timeline = this.groups[step.group].group.timeline || [];
    return timeline.find((entry) => entry.clip === step.clip)?.n ?? null;
  }

  playingGroup(step) {
    if (!step) return null;
    if (step.phase === "closing") return this.followed ?? this.state.view;
    if (step.group !== null && step.group !== undefined) return step.group;
    if (step.part === null || step.part === undefined) return 0;
    return this.groups.findIndex((entry) => entry.partIndex === step.part);
  }

  follow(step) {
    const group = this.playingGroup(step);
    if (group === this.followed) return;
    const previous = this.followed;
    this.followed = group;
    if (
      this.state.adaptive ||
      previous === undefined ||
      previous === null ||
      this.state.view === previous
    ) {
      this.state.view = group;
      this.renderGroup();
    } else {
      this.renderChip();
    }
  }

  practiceRate() {
    if (this.state?.mode === "practice" || this.state?.finished)
      applyAudioRate(this.player);
  }

  async playGroup(index) {
    this.halt();
    const run = {};
    this.run = run;
    this.playingIndex = index;
    this.refreshPlayButtons();
    for (const name of this.groups[index].group.clips || []) {
      if (this.run !== run) break;
      await this.playClip(name);
    }
    if (this.run === run) {
      this.run = null;
      this.playingIndex = null;
      this.refreshPlayButtons();
    }
  }

  async playIntro(partIndex) {
    this.halt();
    const run = {};
    this.run = run;
    for (const name of this.bundle.parts[partIndex].intro?.clips || []) {
      if (this.run !== run) break;
      await this.playClip(name);
    }
    if (this.run === run) this.run = null;
  }

  stopPlayback() {
    this.halt();
    this.playingIndex = null;
    this.refreshPlayButtons();
  }

  refreshPlayButtons() {
    if (this.state?.finished) this.renderReviewButtons();
    else
      for (const button of this.groupNode?.querySelectorAll(
        "[data-exam-play]",
      ) || [])
        button.replaceWith(this.playButton(Number(button.dataset.examPlay)));
  }

  canView(index) {
    if (!this.state.adaptive) return true;
    return index === this.state.view;
  }

  view(index) {
    if (index < 0 || index >= this.groups.length || !this.canView(index))
      return;
    if (this.state.mode === "practice" && this.listening) this.stopPlayback();
    this.state.view = index;
    this.save();
    this.renderGroup();
    this.groupNode?.scrollIntoView({ block: "nearest" });
  }

  groupLocked(index) {
    return this.state.locked.includes(index);
  }

  choose(n, letter) {
    const index = this.groupIndexOf(n);
    if (this.groupLocked(index) || this.state.revealed.includes(n)) return;
    if (this.state.answers[String(n)] === letter) return;
    this.state.answers[String(n)] = letter;
    this.save();
    this.paintAnswer(n);
  }

  reveal(n) {
    if (!this.state.revealed.includes(n)) this.state.revealed.push(n);
    this.save();
    this.paintItem(n);
  }

  askFinish() {
    this.state.confirming = true;
    this.paintStatus();
  }

  keepGoing() {
    this.state.confirming = false;
    this.paintStatus();
  }

  finish() {
    if (!this.state || this.state.finished) return;
    this.halt();
    clearInterval(this.ticker);
    this.releaseWakeLock();
    this.state.confirming = false;
    this.state.finished = true;
    writeStore(attemptKey(this.slugValue), null);

    const outcome = mark(this.bundle, this.state.answers);
    const scale = scaled(this.bundle.scale, outcome.raw);
    this.outcome = outcome;
    this.scale = scale;
    remember(this.slugValue, {
      at: Date.now(),
      mode: this.state.mode,
      adaptive: this.state.adaptive,
      raw: outcome.raw,
      total: outcome.total,
      scale: scale?.score ?? null,
      max: scale?.max ?? null,
      level: scale?.level ?? null,
    });
    if (!this.recordValue && this.saveValue)
      keepPending(this.slugValue, this.state.answers);
    this.currentResult = null;
    if (this.recordValue && this.accountValue) {
      const at = Date.now();
      this.currentResult = `${this.slugValue}:${at}`;
      queueResult({
        id: this.currentResult,
        owner: this.accountValue,
        slug: this.slugValue,
        answers: this.state.answers,
        at,
      });
    }

    this.toggle(this.stageTarget, false);
    this.stageTarget.replaceChildren();
    this.toggle(this.resultTarget, true);
    this.renderResult();
    this.renderHistory();
    this.resultTarget.scrollIntoView({ block: "start" });
    void this.sendQueued();
  }

  async sendQueued() {
    if (!this.recordValue || !this.accountValue) return;
    const options = {
      account: this.accountValue,
      exams: this.indexValue,
      onResult: (entry, result) => this.resultArrived(entry, result),
    };
    if (
      this.currentResult &&
      !["saved", "rejected"].includes(this.recordNode?.dataset.examRecord)
    )
      this.recordState("sending");
    let summary = await drainOutbox(options);
    const pending = (list) =>
      list?.some((entry) => entry.id === this.currentResult);
    const tried = (outcome) =>
      [...outcome.saved, ...outcome.rejected, ...outcome.failed].some(
        (row) => row.entry.id === this.currentResult,
      );
    if (summary && pending(summary.waiting) && !tried(summary))
      summary = await drainOutbox(options);
    if (!summary) return;
    if (pending(summary.waiting)) this.recordState("failed");
    this.noteOutbox(summary);
  }

  resultArrived(entry, result) {
    if (entry.id === this.currentResult)
      this.recordState(result.outcome, result.payload);
  }

  noteOutbox(summary) {
    if (!this.hasHandoverTarget) return;
    const others = (rows) =>
      rows.filter((row) => (row.entry || row).id !== this.currentResult);
    const rejected = others(summary.rejected);
    const waiting = others(summary.waiting);
    const earlier = others(summary.saved).find(
      (row) => row.entry.slug === this.slugValue,
    );
    if (rejected.length) this.handoverNote(this.t("save_rejected"), "amber");
    else if (waiting.length)
      this.handoverNote(this.t("outbox_waiting"), "amber", true);
    else if (earlier)
      this.handoverNote(
        this.t("saved_later", {
          best: earlier.payload.best,
          total: earlier.payload.total,
        }),
        "emerald",
      );
  }

  handoverNote(text, tone, retry = false) {
    const node = this.handoverTarget;
    node.className =
      tone === "emerald"
        ? "rounded-xl border border-emerald-500/50 px-4 py-3 text-sm text-emerald-800 dark:text-emerald-300"
        : "flex flex-wrap items-center gap-2 rounded-xl border border-amber-400 px-4 py-3 text-sm";
    node.replaceChildren(
      h("span", { class: "min-w-0 flex-1", text }),
      retry
        ? h("button", {
            type: "button",
            class:
              "min-h-11 rounded-lg border border-border px-3 text-sm font-medium hover:bg-muted mouse:min-h-9",
            "data-exam-outbox-retry": "",
            text: this.t("save_retry"),
            onclick: () => this.sendQueued(),
          })
        : null,
    );
    node.dataset.examNote = tone;
    node.hidden = false;
  }

  async handOver() {
    if (!this.recordValue || !this.hasHandoverTarget) return;
    const answers = takePending(this.slugValue);
    if (!answers) return;

    const result = await postResult(this.recordValue, answers);
    if (result.outcome === "saved")
      this.handoverNote(
        this.t("door_saved", {
          score: result.payload.score,
          best: result.payload.best,
          total: result.payload.total,
        }),
        "emerald",
      );
    else if (result.outcome === "rejected")
      this.handoverNote(this.t("save_rejected"), "amber");
    else {
      keepPending(this.slugValue, answers);
      this.handoverNote(this.t("door_save_failed"), "amber");
    }
  }

  recordState(state, payload) {
    const node = this.recordNode;
    if (!node?.isConnected) return;
    node.dataset.examRecord = state;
    if (state === "sending") return;
    if (state === "saved") {
      node.className = "text-sm text-emerald-700 dark:text-emerald-400";
      node.replaceChildren(
        this.t("saved", { best: payload.best, total: payload.total }),
      );
      return;
    }
    node.className =
      "flex flex-wrap items-center gap-2 text-sm text-amber-700 dark:text-amber-400";
    node.replaceChildren(
      h("span", {
        class: "min-w-0 flex-1",
        text: this.t(state === "rejected" ? "save_rejected" : "save_failed"),
      }),
      state === "rejected"
        ? null
        : h("button", {
            type: "button",
            class:
              "min-h-11 rounded-lg border border-border px-3 text-sm font-medium text-foreground hover:bg-muted mouse:min-h-9",
            "data-exam-save-retry": "",
            text: this.t("save_retry"),
            onclick: () => this.sendQueued(),
          }),
    );
  }

  again() {
    this.state = null;
    this.toggle(this.resultTarget, false);
    this.resultTarget.replaceChildren();
    this.toggle(this.setupTarget, true);
    this.offerResume();
    this.setupTarget.scrollIntoView({ block: "start" });
  }

  openZoom(paths) {
    this.zoomFrameTarget.replaceChildren(
      ...paths.map((path) =>
        this.picture(path, { cls: "block h-auto max-w-full" }),
      ),
    );
    this.zoomTarget.showModal();
  }

  toggleZoom() {
    for (const image of this.zoomFrameTarget.querySelectorAll("img")) {
      const zoomed = image.classList.toggle("max-w-none");
      if (image.dataset.fit)
        image.style.width = zoomed ? "200%" : image.dataset.fit;
      else image.classList.toggle(ZOOMED[0], zoomed);
    }
  }

  closeZoom() {
    this.zoomTarget.close();
  }

  renderStage() {
    this.statusParts = null;
    this.statusNode = h("div");
    this.chipNode = h("div");
    this.groupNode = h("section");
    this.navNode = h("div");
    this.stageTarget.replaceChildren(
      this.statusNode,
      this.chipNode,
      this.groupNode,
      this.navNode,
    );
    this.followed = undefined;
    this.renderStatus();
    this.renderGroup();
  }

  answeredCount() {
    return Object.keys(this.state.answers).length;
  }

  statusText() {
    if (!this.examListening() || !this.current) return null;
    if (this.flow === "failed") return this.t("audio_failed");
    if (this.flow === "interrupted") return this.t("audio_paused");
    const step = this.current;
    const seconds = this.remaining ?? step.seconds;
    if (step.kind === "pause") return this.t("pause", { seconds });
    if (step.kind === "answer") return this.t("answer_window", { seconds });
    if (step.kind === "lock") return this.t("locked");
    const label = this.clipLabel(step);
    if (
      this.flow === "loading" &&
      Date.now() - (this.flowSince || 0) >= LOADING_NOTICE_MS
    )
      return `${label} · ${this.t("audio_loading")}`;
    const tail = this.answerTail(step);
    if (tail !== null) return this.t("answer_window", { seconds: tail });
    return label;
  }

  clipLabel(step) {
    if (step.phase === "opening") return this.t("opening");
    if (step.phase === "closing") return this.t("closing");
    if (step.phase === "intro")
      return `${this.t("part", { n: this.bundle.parts[step.part].id })} · ${this.t("instructions")}`;
    const numbers = this.groups[step.group].numbers;
    const label =
      this.speaking !== null && numbers.length > 1
        ? this.t("question", { n: this.speaking })
        : this.questionsLabel(numbers);
    return step.plays > 1
      ? `${label} · ${this.t("play_of", { n: step.play, total: step.plays })}`
      : label;
  }

  answerTail(step) {
    if (!step.answerTail || this.flow !== "playing") return null;
    const left = this.player.duration - this.player.currentTime;
    if (!Number.isFinite(left) || left > step.answerTail) return null;
    return Math.max(0, Math.ceil(left));
  }

  refreshStatus() {
    if (this.statusText() !== this.statusShown) this.paintStatus();
  }

  flowControl() {
    if (!this.examListening() || this.state.finished) return null;
    const failed = this.flow === "failed";
    if (!failed && this.flow !== "interrupted") return null;
    return h("button", {
      type: "button",
      class:
        "min-h-11 rounded-lg bg-primary px-4 text-sm font-semibold text-primary-foreground hover:opacity-90 mouse:min-h-9",
      [failed ? "data-exam-retry" : "data-exam-continue"]: "",
      text: this.t(failed ? "audio_retry" : "audio_continue"),
      onclick: () => (failed ? this.retryClip() : this.continueClip()),
    });
  }

  questionLabel(item) {
    const label = this.t("question", { n: item.n });
    return item.local ? `${label} (${item.local})` : label;
  }

  questionsLabel(numbers) {
    if (numbers.length === 1) return this.t("question", { n: numbers[0] });
    return this.t("questions_range", {
      from: numbers[0],
      to: numbers.at(-1),
    });
  }

  renderStatus() {
    if (!this.statusNode || !this.state || this.state.finished) return;
    if (!this.statusParts) this.buildStatus();
    this.paintStatus();
  }

  buildStatus() {
    const badge = h("span", {
      class:
        "rounded-full border border-border px-2 py-0.5 text-xs font-medium",
    });
    const answered = h("span", {
      class: "text-xs tabular-nums text-muted-foreground",
    });
    const timer = this.state.deadline
      ? h("span", { role: "timer", "data-exam-clock": "" })
      : null;
    const finishButton = h("button", {
      type: "button",
      class: `${timer ? "" : "ml-auto "}min-h-11 rounded-lg border border-border px-3 text-sm font-medium hover:bg-muted mouse:min-h-9`,
      "data-exam-hand-in": "",
      text: this.t("finish"),
      onclick: () => this.askFinish(),
    });
    const live = h("div");
    const confirmText = h("span", { class: "min-w-0 flex-1" });
    const confirm = h(
      "div",
      {
        class:
          "flex flex-wrap items-center gap-2 rounded-lg border border-amber-400 bg-amber-500/10 px-3 py-2 text-sm",
        hidden: true,
      },
      confirmText,
      h("button", {
        type: "button",
        class:
          "min-h-11 rounded-lg bg-primary px-3 text-sm font-semibold text-primary-foreground hover:opacity-90 mouse:min-h-9",
        "data-exam-finish": "",
        text: this.t("finish_yes"),
        onclick: () => this.finish(),
      }),
      h("button", {
        type: "button",
        class:
          "min-h-11 rounded-lg border border-border px-3 text-sm font-medium hover:bg-muted mouse:min-h-9",
        "data-exam-keep-going": "",
        text: this.t("finish_no"),
        onclick: () => this.keepGoing(),
      }),
    );
    this.statusParts = { badge, answered, timer, live, confirm, confirmText };
    this.statusNode.className =
      "sticky top-14 z-20 -mx-4 space-y-2 border-b border-border bg-background/95 px-4 py-2 backdrop-blur md:top-[6.1rem]";
    this.statusNode.replaceChildren(
      h(
        "div",
        { class: "flex flex-wrap items-center gap-2" },
        badge,
        answered,
        timer,
        finishButton,
      ),
      live,
      confirm,
    );
  }

  paintStatus() {
    const parts = this.statusParts;
    if (!parts || !this.state || this.state.finished) return;
    parts.badge.textContent = this.modeLabel(this.state);
    parts.answered.textContent = this.t("answered", {
      count: this.answeredCount(),
      total: this.bundle.count,
    });
    this.paintClock();
    this.paintLive();
    parts.confirm.hidden = !this.state.confirming;
    parts.confirmText.textContent = this.t("finish_confirm", {
      count: this.bundle.count - this.answeredCount(),
    });
  }

  paintClock() {
    const timer = this.statusParts?.timer;
    if (!timer || !this.state?.deadline) return;
    const left = secondsLeft(this.state.deadline);
    const text = clock(left);
    if (timer.textContent !== text) timer.textContent = text;
    timer.className = `ml-auto text-lg font-bold tabular-nums ${left <= 60 ? "text-red-600" : ""}`;
  }

  paintLive() {
    const parts = this.statusParts;
    const status = this.statusText();
    this.statusShown = status;
    this.statusNode.dataset.examFlow = this.examListening() ? this.flow : "";
    const trouble = this.flow === "failed" || this.flow === "interrupted";
    const shape = status
      ? `${trouble && this.examListening() ? this.flow : "plain"}`
      : "none";
    if (shape !== parts.liveShape) {
      parts.liveShape = shape;
      const control = this.flowControl();
      parts.message = status
        ? h("p", {
            class: `text-sm font-medium ${control ? "min-w-0 flex-1" : ""}`,
            "aria-live": trouble ? "assertive" : "polite",
          })
        : null;
      parts.live.replaceChildren(
        ...(control
          ? [
              h(
                "div",
                {
                  class: `flex flex-wrap items-center gap-2 rounded-lg border px-3 py-2 ${this.flow === "failed" ? "border-amber-400 bg-amber-500/10" : "border-primary/40 bg-primary/10"}`,
                  role: this.flow === "failed" ? "alert" : null,
                },
                parts.message,
                control,
              ),
            ]
          : [parts.message].filter(Boolean)),
      );
    }
    if (parts.message) {
      parts.message.dataset.examStatus = this.current?.kind || "";
      if (parts.message.textContent !== status)
        parts.message.textContent = status;
    }
  }

  renderChip() {
    if (!this.chipNode) return;
    const playing = this.followed;
    if (
      !this.examListening() ||
      playing === null ||
      playing === undefined ||
      playing === this.state.view
    ) {
      this.chipNode.replaceChildren();
      return;
    }
    this.chipNode.replaceChildren(
      h(
        "div",
        {
          class:
            "flex items-center gap-2 rounded-lg border border-primary/40 bg-primary/10 px-3 py-2 text-sm",
        },
        h("span", {
          class: "min-w-0 flex-1",
          text: this.t("now_playing", {
            label: this.questionsLabel(this.groups[playing].numbers),
          }),
        }),
        h("button", {
          type: "button",
          class:
            "min-h-11 rounded-lg border border-border bg-card px-3 text-sm font-medium hover:bg-muted mouse:min-h-9",
          text: this.t("go"),
          onclick: () => this.view(playing),
        }),
      ),
    );
  }

  paths(piece) {
    const paths = piece?.images?.length ? piece.images : [piece?.image];
    return paths.filter(Boolean);
  }

  size(path) {
    const size = this.bundle.image_sizes?.[path];
    return Array.isArray(size) && size[0] > 0 && size[1] > 0 ? size : null;
  }

  frameWidth(paths, scale = 1) {
    const sizes = paths.map((path) => this.size(path));
    if (!sizes.length || sizes.some((size) => !size)) return null;
    return `width: min(100%, ${Math.round(Math.max(...sizes.map((size) => size[0])) * scale) + 2}px)`;
  }

  picture(path, { cls, lazy = false, scale = 1 }) {
    const size = this.size(path);
    const fit = size ? `min(100%, ${Math.round(size[0] * scale)}px)` : null;
    return h("img", {
      src: this.imageUrl(path),
      alt: "",
      class: cls,
      decoding: "async",
      loading: lazy ? "lazy" : null,
      "data-fit": fit,
      style: size
        ? `width: ${fit}; aspect-ratio: ${size[0]} / ${size[1]}`
        : null,
    });
  }

  shownPictures(piece) {
    return piece && !piece.text ? this.paths(piece) : [];
  }

  warm(index) {
    const entry = this.groups?.[index];
    if (!entry) return;
    const group = entry.group;
    const pieces = [
      group.context,
      ...group.items.flatMap((item) => [item.stem, ...item.options]),
    ];
    const first = this.groups.findIndex(
      (candidate) => candidate.partIndex === entry.partIndex,
    );
    const paths = pieces.flatMap((piece) => this.shownPictures(piece));
    if (first === index) paths.push(...this.paths(entry.part.intro));
    for (const path of paths) {
      const url = this.imageUrl(path);
      if (this.warmed.has(url)) continue;
      this.warmed.add(url);
      const image = new Image();
      image.decoding = "async";
      image.src = url;
    }
  }

  zoomButton(piece, label, extra = "") {
    return h("button", {
      type: "button",
      class: `min-h-11 shrink-0 rounded-md px-2 text-xs font-medium text-primary underline underline-offset-2 mouse:min-h-8 ${extra}`,
      text: label,
      onclick: (event) => {
        event.stopPropagation();
        this.openZoom(this.paths(piece));
      },
    });
  }

  lines(text, emphasis) {
    const characters = Array.from(String(text));
    const bold = characters.map(() => false);
    const underline = characters.map(() => false);
    for (const span of Array.isArray(emphasis) ? emphasis : []) {
      const [start, length, kind] = span;
      for (let i = Number(start); i < Number(start) + Number(length); i += 1) {
        if (i < 0 || i >= characters.length) continue;
        if (kind !== "underline") bold[i] = true;
        if (kind !== "bold") underline[i] = true;
      }
    }
    const rows = [[]];
    characters.forEach((character, index) => {
      if (character === "\n") rows.push([]);
      else
        rows.at(-1).push({
          character,
          look: `${bold[index] ? "b" : ""}${underline[index] ? "u" : ""}`,
        });
    });
    return rows
      .filter((row) => row.some(({ character }) => character.trim()))
      .map((row) => {
        const runs = [];
        for (const { character, look } of row) {
          const last = runs.at(-1);
          if (last && last.look === look) last.text += character;
          else runs.push({ text: character, look });
        }
        return h(
          "p",
          {},
          runs.map((run) => this.emphasized(run.text, run.look)),
        );
      });
  }

  emphasized(text, look) {
    if (!look) return document.createTextNode(text);
    const underlined = look.includes("u")
      ? h("u", {
          class: "underline decoration-1 underline-offset-4",
          "data-exam-emphasis": look.includes("b") ? null : "underline",
          text,
        })
      : null;
    if (!look.includes("b")) return underlined;
    return h(
      "strong",
      {
        class: "font-bold [-webkit-text-stroke:0.035em_currentColor]",
        "data-exam-emphasis": look.includes("u") ? "bold underline" : "bold",
      },
      underlined || text,
    );
  }

  content(
    piece,
    { large = false, inert = false, lazy = false, page = false } = {},
  ) {
    const scale = page ? PAGE_SCALE : 1;
    if (!piece) return null;
    const nodes = [];
    if (piece.text) {
      nodes.push(
        h(
          "div",
          {
            class: `space-y-1 break-words ${large ? "text-lg leading-relaxed" : "text-base leading-relaxed"}`,
            lang: "zh-TW",
          },
          this.lines(piece.text, piece.emphasis),
        ),
      );
      if (piece.image && !inert)
        nodes.push(this.zoomButton(piece, this.t("original")));
    } else if (piece.image && inert) {
      nodes.push(
        this.paths(piece).map((path) =>
          this.picture(path, {
            cls: "block h-auto max-w-full rounded-md bg-white",
            lazy,
          }),
        ),
      );
    } else if (piece.image) {
      const paths = this.paths(piece);
      nodes.push(
        h(
          "button",
          {
            type: "button",
            class:
              "block min-h-11 max-w-full space-y-1 rounded-md border border-border bg-white",
            style: this.frameWidth(paths, scale),
            "aria-label": this.t("zoom"),
            onclick: (event) => {
              event.stopPropagation();
              this.openZoom(paths);
            },
          },
          paths.map((path) =>
            this.picture(path, { cls: "block h-auto max-w-full", lazy, scale }),
          ),
        ),
      );
    }
    return nodes.length
      ? h("div", { class: "w-full min-w-0 space-y-1" }, nodes)
      : null;
  }

  sharedOptions(group) {
    if (!group.options_shared) return null;
    const options = group.items[0]?.options || [];
    return h(
      "div",
      { class: "grid gap-2 rounded-xl border border-border bg-muted/40 p-3" },
      options.map((option) =>
        h(
          "div",
          { class: "flex min-w-0 items-center gap-2" },
          h("span", {
            class:
              "inline-flex size-8 shrink-0 items-center justify-center rounded-full border border-border text-sm font-semibold",
            text: option.k,
          }),
          this.content(option),
        ),
      ),
    );
  }

  optionsBare(item) {
    return item.options.every((option) => !option.text && !option.image);
  }

  optionContext(item, review) {
    const n = item.n;
    const index = this.groupIndexOf(n);
    const shown = review || this.state.revealed.includes(n);
    return {
      n,
      review,
      shown,
      chosen: this.state.answers[String(n)] ?? null,
      expected: this.bundle.key?.[String(n)] ?? null,
      frozen: review || shown || this.groupLocked(index),
      bare:
        this.optionsBare(item) ||
        Boolean(this.groups[index].group.options_shared),
    };
  }

  optionLook(context, option) {
    const selected = context.chosen === option.k;
    const right = context.shown && option.k === context.expected;
    const wrong = context.shown && selected && option.k !== context.expected;
    const pictured = !context.bare && !option.text && Boolean(option.image);
    const tone = right
      ? "border-emerald-500 bg-emerald-500/10"
      : wrong
        ? "border-red-500 bg-red-500/10"
        : selected
          ? "border-primary bg-primary/10"
          : "border-border bg-card hover:bg-muted";
    const cursor = context.frozen ? "cursor-default" : "cursor-pointer";
    return {
      selected,
      right,
      wrong,
      pictured,
      button: pictured
        ? `flex w-full min-w-0 flex-col items-stretch gap-1 rounded-lg border p-1.5 text-left ${tone} ${cursor}`
        : `flex min-h-11 min-w-0 items-center gap-2 rounded-lg border px-2 py-1.5 text-left ${context.bare ? "" : "flex-1"} ${tone} ${cursor}`,
      letter: `inline-flex size-8 shrink-0 items-center justify-center rounded-full border text-sm font-semibold ${selected ? "border-primary bg-primary text-primary-foreground" : "border-border"}`,
    };
  }

  groupIndexOf(n) {
    return this.groups.findIndex((entry) => entry.numbers.includes(n));
  }

  itemOf(n) {
    return this.groups[this.groupIndexOf(n)]?.group.items.find(
      (item) => item.n === n,
    );
  }

  optionNodes(item, { review = false } = {}) {
    const context = this.optionContext(item, review);
    const n = item.n;

    const nodes = item.options.map((option) => {
      const look = this.optionLook(context, option);
      const letter = h("span", {
        class: look.letter,
        "data-exam-letter": "",
        text: option.k,
      });
      const marks = [];
      if (look.right)
        marks.push(
          h("span", {
            class:
              "ml-auto shrink-0 text-xs font-medium text-emerald-700 dark:text-emerald-400",
            text: this.t("correct_answer"),
          }),
        );
      if (look.wrong || (review && look.selected && !look.right))
        marks.push(
          h("span", {
            class:
              "ml-auto shrink-0 text-xs font-medium text-red-700 dark:text-red-400",
            text: this.t("your_answer"),
          }),
        );
      const body = context.bare
        ? null
        : this.content(option, { inert: true, lazy: review });
      const choice = h(
        "button",
        {
          type: "button",
          role: "radio",
          "aria-checked": String(look.selected),
          "data-exam-option": `${n}${option.k}`,
          disabled: context.frozen,
          class: look.button,
          onclick: () => this.choose(n, option.k),
        },
        look.pictured
          ? [
              h(
                "span",
                { class: "flex min-h-11 items-center gap-2 pr-24" },
                letter,
                marks,
              ),
              body,
            ]
          : [letter, body, marks],
      );
      if (context.bare || !option.image) return choice;
      if (look.pictured)
        return h(
          "div",
          { class: "relative" },
          choice,
          this.zoomButton(option, this.t("zoom"), "absolute right-1 top-1.5"),
        );
      return h(
        "div",
        { class: "flex items-center gap-1" },
        choice,
        this.zoomButton(option, this.t("original")),
      );
    });

    return h(
      "div",
      {
        class: context.bare ? "flex flex-wrap gap-2" : "grid gap-2",
        role: "radiogroup",
        "aria-label": this.questionLabel(item),
      },
      nodes,
    );
  }

  paintAnswer(n) {
    const item = this.itemOf(n);
    if (item && this.groupNode) {
      const context = this.optionContext(item, false);
      for (const option of item.options) {
        const button = this.groupNode.querySelector(
          `[data-exam-option="${n}${option.k}"]`,
        );
        if (!button) continue;
        const look = this.optionLook(context, option);
        button.setAttribute("aria-checked", String(look.selected));
        button.className = look.button;
        const letter = button.querySelector("[data-exam-letter]");
        if (letter) letter.className = look.letter;
      }
    }
    this.paintCell(n);
    this.paintStatus();
  }

  paintItem(n) {
    const item = this.itemOf(n);
    const node = this.groupNode?.querySelector(`#exam-q${n}`);
    if (item && node) node.replaceWith(this.itemNode(item));
    this.paintCell(n);
  }

  paintSpeaking() {
    if (!this.groupNode) return;
    for (const node of this.groupNode.querySelectorAll("[data-exam-item]"))
      node.className = this.itemClass(Number(node.dataset.examItem), false);
  }

  itemNode(item, { review = false } = {}) {
    const n = item.n;
    const children = [
      h("div", {
        class: "text-xs font-semibold tabular-nums text-muted-foreground",
        text: this.questionLabel(item),
      }),
      this.content(item.stem, { large: true, lazy: review }),
      this.optionNodes(item, { review }),
    ];
    if (review) {
      const given = this.state.answers[String(n)];
      if (!given)
        children.push(
          h("p", {
            class: "text-xs font-medium text-red-700 dark:text-red-400",
            text: this.t("no_answer"),
          }),
        );
      if (this.state.revealed.includes(n))
        children.push(
          h("p", {
            class: "text-xs text-muted-foreground",
            text: this.t("revealed"),
          }),
        );
      if (item.explanation) children.push(this.explanation(item));
    } else if (
      this.state.mode === "practice" &&
      !this.state.revealed.includes(n)
    ) {
      children.push(
        h("button", {
          type: "button",
          class:
            "min-h-11 rounded-lg border border-border px-3 text-sm font-medium hover:bg-muted mouse:min-h-9",
          "data-exam-reveal": String(n),
          text: this.t("check"),
          onclick: () => this.reveal(n),
        }),
      );
    }
    return h(
      "div",
      {
        class: this.itemClass(n, review),
        id: `exam-q${n}`,
        "data-exam-item": String(n),
      },
      children,
    );
  }

  explanation(item) {
    const { text, misprint } = item.explanation;
    const key = this.bundle.key?.[String(item.n)];
    return h(
      "details",
      {
        class: "rounded-lg border border-border px-3",
        "data-exam-explanation": String(item.n),
      },
      h("summary", {
        class: "cursor-pointer py-3 text-sm font-medium md:py-2",
        text: this.t("explanation"),
      }),
      h(
        "div",
        { class: "space-y-2 pb-3" },
        misprint
          ? h("p", {
              class:
                "rounded-lg border border-amber-400 bg-amber-500/10 px-3 py-2 text-sm",
              "data-exam-misprint": "",
              text: this.t("misprint", { printed: misprint, key }),
            })
          : null,
        h(
          "div",
          { class: "space-y-1 text-base leading-relaxed", lang: "zh-TW" },
          h("p", { class: "font-semibold", text: `正答：（${key}）` }),
          this.lines(text),
        ),
      ),
    );
  }

  itemClass(n, review) {
    const speaking = !review && this.examListening() && this.speaking === n;
    return `space-y-3 rounded-xl border bg-card p-3 sm:p-4 ${speaking ? "border-primary ring-2 ring-primary/40" : "border-border"}`;
  }

  introContent(intro) {
    const language = this.bundle.edition || "en";
    const picture = intro.image
      ? this.content(
          { image: intro.image, images: intro.images },
          { page: true },
        )
      : null;
    if (!intro.text) return picture;

    const runs = String(intro.text)
      .split("\n")
      .filter((line) => line.trim())
      .map((line) =>
        h(
          "p",
          { lang: language },
          line
            .split(MANDARIN_RUN)
            .filter(Boolean)
            .map((run) =>
              MANDARIN_RUN.test(run)
                ? h("span", { lang: "zh-TW", text: run })
                : document.createTextNode(run),
            ),
        ),
      );
    return h(
      "div",
      { class: "min-w-0 space-y-1" },
      picture,
      h(
        "div",
        {
          class: picture
            ? "sr-only"
            : "space-y-1 break-words text-base leading-relaxed",
          lang: language,
          "data-exam-intro-text": "",
        },
        runs,
      ),
    );
  }

  partHeader(entry, { withIntro }) {
    const part = entry.part;
    if (!this.mockValue)
      return h("p", {
        class: "text-sm font-medium",
        lang: "zh-TW",
        text: part.title,
      });
    const header = h(
      "div",
      { class: "flex flex-wrap items-baseline gap-x-2" },
      h("span", {
        class:
          "text-xs font-semibold uppercase tracking-wide text-muted-foreground",
        text: this.t("part", { n: part.id }),
      }),
      h("span", {
        class: "text-sm font-medium",
        lang: "zh-TW",
        text: partTitle(part.title),
      }),
    );
    if (!withIntro || !part.intro || (!part.intro.text && !part.intro.image))
      return header;
    const playIntro =
      this.listening &&
      (this.state.mode === "practice" || this.state.finished) &&
      part.intro.clips?.length
        ? h("button", {
            type: "button",
            class:
              "min-h-11 rounded-lg border border-border px-3 text-sm font-medium hover:bg-muted mouse:min-h-9",
            text: this.t("play"),
            onclick: () => this.playIntro(entry.partIndex),
          })
        : null;
    return h(
      "div",
      { class: "space-y-2" },
      header,
      h(
        "details",
        {
          class: "rounded-lg border border-border px-3",
          "data-exam-intro": String(entry.partIndex),
          open: this.introShown(entry.partIndex),
          ontoggle: (event) =>
            this.introOpen.set(entry.partIndex, event.target.open),
        },
        h("summary", {
          class: "cursor-pointer py-3 text-sm font-medium md:py-2",
          text: this.t("instructions"),
        }),
        h(
          "div",
          { class: "space-y-2 pb-3" },
          this.introContent(part.intro),
          playIntro,
        ),
      ),
    );
  }

  introShown(partIndex) {
    if (
      this.examListening() &&
      this.current?.phase === "intro" &&
      this.current.part === partIndex
    )
      return true;
    return this.introOpen.get(partIndex) ?? true;
  }

  playButton(index) {
    const playing = this.playingIndex === index && this.run;
    return h("button", {
      type: "button",
      class:
        "inline-flex min-h-11 items-center gap-2 rounded-lg bg-primary px-4 text-sm font-semibold text-primary-foreground hover:opacity-90 mouse:min-h-9",
      "data-exam-play": String(index),
      text: playing ? this.t("stop") : this.t("play"),
      onclick: () => (playing ? this.stopPlayback() : this.playGroup(index)),
    });
  }

  renderGroup() {
    if (!this.groupNode || !this.state || this.state.finished) return;
    const index = this.state.view;
    const entry = this.groups[index];
    const first = this.groups.findIndex(
      (candidate) => candidate.partIndex === entry.partIndex,
    );
    const locked = this.groupLocked(index);

    const children = [this.partHeader(entry, { withIntro: first === index })];
    if (this.listening && this.state.mode === "practice")
      children.push(h("div", {}, this.playButton(index)));
    children.push(this.content(entry.group.context, { large: true }));
    children.push(this.sharedOptions(entry.group));
    if (locked)
      children.push(
        h("p", {
          class: "text-xs font-medium text-muted-foreground",
          text: this.t("locked"),
        }),
      );
    children.push(entry.group.items.map((item) => this.itemNode(item)));

    this.groupNode.className = "space-y-3";
    this.groupNode.replaceChildren(
      ...children.flat(Number.POSITIVE_INFINITY).filter(Boolean),
    );
    this.renderChip();
    this.renderNav();
    this.warm(index + 1);
  }

  renderNav() {
    if (!this.navNode) return;
    const index = this.state.view;
    const free = !this.state.adaptive;
    const stepper = free
      ? h(
          "div",
          { class: "flex items-center justify-between gap-2" },
          h("button", {
            type: "button",
            class:
              "min-h-11 rounded-lg border border-border px-4 text-sm font-medium hover:bg-muted disabled:opacity-40 mouse:min-h-9",
            disabled: index === 0,
            text: this.t("previous"),
            onclick: () => this.view(index - 1),
          }),
          h("button", {
            type: "button",
            class:
              "min-h-11 rounded-lg border border-border px-4 text-sm font-medium hover:bg-muted disabled:opacity-40 mouse:min-h-9",
            "data-exam-next": "",
            disabled: index === this.groups.length - 1,
            text: this.t("next"),
            onclick: () => this.view(index + 1),
          }),
        )
      : null;

    const cells = this.groups.flatMap((entry) =>
      entry.numbers.map((n) =>
        h("button", {
          type: "button",
          class: this.cellClass(entry, n),
          disabled: !free,
          "aria-current": entry.index === index ? "true" : null,
          "data-exam-cell": String(n),
          text: String(n),
          onclick: () => this.view(entry.index),
        }),
      ),
    );

    this.navNode.className = "space-y-3";
    this.navNode.replaceChildren(
      ...[
        stepper,
        h(
          "div",
          {
            class: "grid grid-cols-7 gap-1 sm:grid-cols-10",
            "data-exam-nav": "",
          },
          cells,
        ),
      ].filter(Boolean),
    );
  }

  cellClass(entry, n) {
    const answered = Boolean(this.state.answers[String(n)]);
    const current = entry.index === this.state.view;
    const revealed = this.state.revealed.includes(n);
    const correct =
      revealed &&
      this.state.answers[String(n)] === this.bundle.key?.[String(n)];
    const tone = revealed
      ? correct
        ? "border-emerald-500 bg-emerald-500/15"
        : "border-red-500 bg-red-500/15"
      : answered
        ? "border-primary bg-primary text-primary-foreground"
        : "border-border bg-card";
    return `h-11 min-w-0 rounded-md border text-sm font-medium tabular-nums mouse:h-9 md:text-xs ${tone} ${current ? "ring-2 ring-primary ring-offset-1 ring-offset-background" : ""} disabled:opacity-60`;
  }

  paintCell(n) {
    const cell = this.navNode?.querySelector(`[data-exam-cell="${n}"]`);
    const entry = this.groups[this.groupIndexOf(n)];
    if (cell && entry) cell.className = this.cellClass(entry, n);
  }

  renderResult() {
    const outcome = this.outcome;
    const scale = this.scale;
    const summary = [
      h("h2", { class: "text-xl font-bold", text: this.t("result_title") }),
      h("p", {
        class: "text-3xl font-bold tabular-nums",
        "data-exam-raw": String(outcome.raw),
        text: `${outcome.raw} / ${outcome.total}`,
      }),
      h("p", {
        class: "text-sm text-muted-foreground",
        text: this.t("raw", { score: outcome.raw, total: outcome.total }),
      }),
    ];
    if (scale) {
      const score = scale.score ?? "—";
      summary.push(
        h("p", {
          class: "text-base font-semibold tabular-nums",
          "data-exam-scale": String(score),
          text:
            scale.max !== null
              ? this.t("scale", { score, max: scale.max })
              : this.t("scale_only", { score }),
        }),
      );
      if (scale.leveled)
        summary.push(
          h("p", {
            class: "text-base font-semibold",
            "data-exam-level": scale.level || "",
            text: scale.level
              ? this.t("level", { level: this.levelName(scale.level) })
              : this.t("no_level"),
          }),
        );
      if (scale.leveled && this.publishedLevels)
        summary.push(
          h("p", {
            class: "text-xs text-muted-foreground",
            text: this.t("level_source"),
          }),
        );
    }
    this.recordNode = h("div", {
      class: "text-sm text-muted-foreground",
      text: this.recordValue || this.saveValue ? "" : this.t("device_note"),
    });
    summary.push(this.recordNode);
    if (!this.recordValue && this.saveValue)
      summary.push(
        h(
          "div",
          {
            class:
              "space-y-2 rounded-xl border border-primary/40 bg-primary/5 px-4 py-3",
            "data-exam-save": "",
          },
          h("p", { class: "text-sm", text: this.t("door_save_body") }),
          h("a", {
            href: this.saveValue,
            "data-turbo": "false",
            class:
              "inline-flex min-h-11 items-center rounded-lg bg-primary px-4 text-sm font-semibold text-primary-foreground hover:opacity-90 mouse:min-h-9",
            text: this.t("door_save_cta"),
          }),
        ),
      );

    const parts =
      this.mockValue &&
      h(
        "div",
        { class: "space-y-2" },
        h("h3", {
          class:
            "text-sm font-semibold uppercase tracking-wide text-muted-foreground",
          text: this.t("by_part"),
        }),
        outcome.parts.map((part) =>
          h(
            "div",
            { class: "space-y-1" },
            h(
              "div",
              { class: "flex items-baseline justify-between gap-3 text-sm" },
              h(
                "span",
                { class: "min-w-0" },
                h("span", {
                  class: "font-medium",
                  text: this.t("part", { n: part.id }),
                }),
                partTitle(part.title)
                  ? h("span", {
                      lang: "zh-TW",
                      text: ` · ${partTitle(part.title)}`,
                    })
                  : null,
              ),
              h("span", {
                class: "shrink-0 tabular-nums",
                text: `${part.correct} / ${part.total}`,
              }),
            ),
            h(
              "div",
              { class: "h-2 overflow-hidden rounded-full bg-muted" },
              h("div", {
                class: "h-full rounded-full bg-emerald-500",
                style: `width: ${part.total ? Math.round((part.correct * 100) / part.total) : 0}%`,
              }),
            ),
          ),
        ),
      );

    const actions = h(
      "div",
      { class: "flex flex-wrap gap-2" },
      h("button", {
        type: "button",
        class:
          "min-h-11 rounded-lg bg-primary px-4 text-sm font-semibold text-primary-foreground hover:opacity-90 mouse:min-h-9",
        text: this.t("again"),
        onclick: () => this.again(),
      }),
      h("a", {
        href: this.indexValue,
        class:
          "inline-flex min-h-11 items-center rounded-lg border border-border px-4 text-sm font-medium hover:bg-muted mouse:min-h-9",
        text: this.t("all_papers"),
      }),
    );

    this.reviewNode = h("div", { class: "space-y-4" });
    this.reviewFilter = h("div");
    this.onlyMissed = false;
    this.renderReview();

    const blocks = [
      h(
        "div",
        { class: "space-y-3 rounded-2xl border border-border bg-card p-4" },
        summary,
      ),
      parts &&
        h(
          "div",
          { class: "rounded-2xl border border-border bg-card p-4" },
          parts,
        ),
      actions,
      h(
        "section",
        { class: "space-y-3" },
        h("h3", { class: "text-lg font-semibold", text: this.t("review") }),
        this.reviewFilter,
        this.reviewNode,
      ),
    ];
    this.resultTarget.replaceChildren(...blocks.filter(Boolean));
  }

  missed() {
    return new Set(
      this.outcome.items.filter((item) => !item.correct).map((item) => item.n),
    );
  }

  renderReviewFilter(missed) {
    if (missed === 0 || missed === this.outcome.total) return;
    const choice = (only, text) =>
      h("button", {
        type: "button",
        class: `min-h-11 rounded-lg border px-4 text-sm font-medium mouse:min-h-9 ${this.onlyMissed === only ? "border-primary bg-primary/10" : "border-border hover:bg-muted"}`,
        "aria-pressed": String(this.onlyMissed === only),
        "data-exam-filter": only ? "missed" : "all",
        text,
        onclick: () => {
          this.stopPlayback();
          this.onlyMissed = only;
          this.renderReview();
          this.reviewFilter
            .querySelector(`[data-exam-filter=${only ? "missed" : "all"}]`)
            ?.focus();
        },
      });
    this.reviewFilter.className = "flex flex-wrap gap-2";
    this.reviewFilter.replaceChildren(
      choice(false, this.t("review_all")),
      choice(true, this.t("review_missed", { count: missed })),
    );
  }

  renderReview() {
    let lastPart = null;
    const missed = this.missed();
    this.renderReviewFilter(missed.size);
    const shown = (item) => !this.onlyMissed || missed.has(item.n);
    const entries = this.groups.filter((entry) =>
      entry.group.items.some(shown),
    );
    const blocks = entries.map((entry) => {
      const children = [];
      if (entry.partIndex !== lastPart) {
        lastPart = entry.partIndex;
        children.push(this.partHeader(entry, { withIntro: false }));
      }
      if (this.listening)
        children.push(h("div", {}, this.playButton(entry.index)));
      children.push(
        this.content(entry.group.context, { large: true, lazy: true }),
      );
      children.push(this.sharedOptions(entry.group));
      if (this.listening) children.push(this.transcript(entry.group));
      children.push(
        entry.group.items
          .filter(shown)
          .map((item) => this.itemNode(item, { review: true })),
      );
      return h(
        "div",
        { class: "space-y-3", "data-exam-review-group": String(entry.index) },
        children.filter(Boolean),
      );
    });
    this.reviewNode.replaceChildren(...blocks);
  }

  transcript(group) {
    const picture = group.transcript
      ? null
      : this.content(
          {
            image: group.transcript_image || group.transcript_images?.[0],
            images: group.transcript_images,
          },
          { lazy: true, page: true },
        );
    if (!group.transcript && !picture) return null;
    return h(
      "details",
      { class: "rounded-lg border border-border px-3" },
      h("summary", {
        class: "cursor-pointer py-3 text-sm font-medium md:py-2",
        text: this.t("transcript"),
      }),
      h(
        "div",
        {
          class: "space-y-1 pb-3 text-base leading-relaxed",
          lang: "zh-TW",
          "data-exam-transcript": picture ? "picture" : "text",
        },
        picture || this.lines(group.transcript, group.transcript_emphasis),
      ),
    );
  }

  renderReviewButtons() {
    if (!this.reviewNode) return;
    for (const button of this.reviewNode.querySelectorAll("[data-exam-play]")) {
      const index = Number(button.dataset.examPlay);
      button.replaceWith(this.playButton(index));
    }
  }

  renderHistory() {
    if (!this.hasHistoryTarget) return;
    const entries = history()[this.slugValue] || [];
    if (!entries.length) {
      this.historyTarget.hidden = true;
      return;
    }
    const top = best(entries);
    const list = h(
      "ul",
      { class: "space-y-1 text-sm" },
      entries.slice(0, 5).map((entry) =>
        h(
          "li",
          { class: "flex flex-wrap items-baseline gap-x-3" },
          h("span", {
            class: "tabular-nums text-muted-foreground",
            text: new Date(entry.at).toLocaleDateString(
              document.documentElement.lang || undefined,
            ),
          }),
          h("span", { text: this.modeLabel(entry) }),
          h("span", {
            class: `font-semibold tabular-nums ${entry === top ? "text-emerald-700 dark:text-emerald-400" : ""}`,
            text: `${entry.raw}/${entry.total}`,
          }),
          entry.scale !== null && entry.scale !== undefined
            ? h("span", {
                class: "tabular-nums text-muted-foreground",
                text: entry.level
                  ? `${entry.scale} · ${this.levelName(entry.level)}`
                  : String(entry.scale),
              })
            : null,
        ),
      ),
    );
    this.historyTarget.hidden = false;
    this.historyTarget.replaceChildren(
      h("h2", {
        class:
          "text-sm font-semibold uppercase tracking-wide text-muted-foreground",
        text: this.t("history"),
      }),
      list,
    );
  }
}

const SILENCE =
  "data:audio/wav;base64,UklGRiQAAABXQVZFZm10IBAAAAABAAEAQB8AAEAfAAABAAgAZGF0YQAAAAA=";
