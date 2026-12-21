import { Controller } from "@hotwired/stimulus";
import { toWav } from "lib/speech_recorder";
import { postGrade } from "lib/grade_request";
import { csrfToken } from "lib/csrf";
import { scrollBehavior } from "lib/motion";

const PRELISTEN_KEY = "pron_prelisten";
const SPEECH_RMS = 0.02;
const MAX_DRILL_TRIES = 5;
const REFERENCE_GRACE_MS = 400;
const LEAD_IN_MS = 550;
const TAKE_GAP_MS = 320;
const TAKE_MIN_MS = 140;
const TAKE_TARGET = 3;
const REPEAT_MAX_SYLLABLES = 4;
const TAKE_PATIENCE_MS = 2800;
const TAKE_SETTLE_MS = 700;
const NO_SPEECH_MS = 7000;

const LEVELS = {
  green: "#10b981",
  amber: "#f59e0b",
  red: "#ef4444",
  dark: "#b91c1c",
  gray: "#9ca3af",
  none: "#d1d5db",
};

const PART_ORDER = ["initial", "medial", "final", "tone", "timbre"];

const BARS = "▁▂▃▄▅▆▇█";
const LEVEL_MARK = {
  green: "4",
  amber: "3",
  red: "2",
  dark: "1",
  gray: "0",
  none: "_",
};
const STYLE_MARK = {
  citation: "s1",
  mixed: "s0",
  word: "s2",
  word_initial: "s3",
  word_medial: "s4",
  word_final: "s9",
  "citation+word_initial": "s5",
  "wi+citation": "s6",
  "wm+word": "s7",
  "word+citation": "s8",
};
const CONF_MARK = { high: "3", medium: "2", low: "1", very_low: "0" };
const AXIS_MARK = {
  tone: "z4",
  initial: "z9",
  sibilant: "z1",
  medial: "z6",
  vowel: "z3",
  coda: "z8",
  timbre: "z2",
  duration: "z7",
};
const CODE_MARK = {
  near: "c0",
  "tone.wrong": "c7",
  "tone.shape": "c2",
  "tone.falls": "cx",
  "tone.rises": "cy",
  "initial.under_aspirated": "c9",
  "initial.over_aspirated": "c4",
  "initial.vot_off": "c1",
  "sibilant.too_front": "c6",
  "sibilant.too_back": "c3",
  "medial.weak": "c8",
  "vowel.open": "c5",
  "vowel.close": "cb",
  "vowel.front": "cd",
  "vowel.back": "cf",
  "vowel.apical": "cz",
  "coda.weak": "ch",
  "coda.ng_for_n": "ck",
  "coda.n_for_ng": "cm",
  "duration.long": "cp",
  "duration.short": "cr",
  "duration.neutral_long": "ct",
  "timbre.drift": "cw",
};
const FIELD_MARK = {
  vot_ms: "q7",
  fric_ms: "q2",
  fric_centroid: "q9",
  fric_spread: "q4",
  centroid_ratio: "q1",
  f1_ratio: "q6",
  f2_ratio: "q3",
  f2_end_ratio: "q8",
  nasal_ratio_tail: "q5",
  nasal_antiformant: "qb",
  duration_ms: "qd",
  voiced_ms: "qf",
  tone_range: "qh",
  tone_slope: "qk",
  f0_register: "qm",
};

export default class extends Controller {
  static targets = [
    "record",
    "status",
    "syllable",
    "prelisten",
    "card",
    "detail",
    "cue",
    "hint",
    "summary",
    "ring",
    "overall",
    "meter",
    "take",
  ];
  static values = {
    labelBusy: String,
    labelQueued: String,
    labelNotRecognized: String,
    labelNotMeasured: String,
    labelNoPart: String,
    labelNoTemplate: String,
    labelPartsTitle: String,
    labelFixTitle: String,
    labelFlowTitle: String,
    labelReadTitle: String,
    labelChartHint: String,
    labelChartRange: String,
    labelWeight: String,
    tonal: { type: Boolean, default: true },
    healthUrl: String,
    gradeUrl: String,
    expected: Array,
    text: String,
    lexemeId: Number,
    audioUrl: String,
    audioStop: Number,
    silenceMs: Number,
    maxMs: Number,
    labelRecord: String,
    labelListening: String,
    labelRecording: String,
    labelArming: String,
    labelRepeatHint: String,
    labelHeardTakes: String,
    labelTakesDone: String,
    labelTakesFull: String,
    labelTakesFinish: String,
    labelTakesWaiting: String,
    labelGrading: String,
    labelDetails: String,
    labelCopy: String,
    labelUnavailable: String,
    labelMicDenied: String,
    labelMicMissing: String,
    labelMicInsecure: String,
    labelNetwork: String,
    labelError: String,
    labelRetry: String,
    labelDrill: String,
    labelDrillSkip: String,
    labelSilence: String,
  };

  connect() {
    this.gone = false;
    this.recording = false;
    this.mode = "word";
    this.prelisten = localStorage.getItem(PRELISTEN_KEY) === "1";
    if (this.hasPrelistenTarget) this.prelistenTarget.checked = this.prelisten;
    this.checkHealth();
  }

  disconnect() {
    this.gone = true;
    this.clearTimers();
    clearTimeout(this.armTimer);
    clearTimeout(this.clipTimer);
    this.teardownMeter();
    this.releaseMic();
    this.silence();
    this.dropTake();
  }

  releaseMic() {
    this.recording = false;
    if (this.recorder) {
      this.recorder.onstop = null;
      if (this.recorder.state !== "inactive") this.recorder.stop();
    }
    this.stream?.getTracks().forEach((track) => track.stop());
    this.stream = null;
  }

  keepTake(blob) {
    this.dropTake();
    this.takeUrl = URL.createObjectURL(blob);
    if (this.hasTakeTarget) this.takeTarget.hidden = false;
  }

  dropTake() {
    if (this.takeUrl) URL.revokeObjectURL(this.takeUrl);
    this.takeUrl = null;
  }

  playTake() {
    if (!this.takeUrl) return;
    this.silence();
    this.player = new Audio(this.takeUrl);
    this.player.play().catch(() => {});
  }

  playModel() {
    this.silence();
    this.playAudio();
  }

  silence() {
    this.player?.pause();
    this.player = null;
  }

  async checkHealth() {
    try {
      const res = await fetch(this.healthUrlValue, {
        signal: AbortSignal.timeout(1500),
      });
      const body = res.ok ? await res.json() : {};
      this.online = body.ok === true;
    } catch {
      this.online = false;
    }
    if (!this.online) this.unavailable();
  }

  unavailable() {
    this.setStatus(this.labelUnavailableValue);
    if (this.hasRecordTarget) {
      this.recordTarget.disabled = true;
      this.recordTarget.classList.add("cursor-not-allowed", "opacity-50");
    }
    this.clearTimers();
  }

  micProblem(error) {
    switch (error?.name) {
      case "NotAllowedError":
      case "SecurityError":
        return window.isSecureContext === false
          ? this.labelMicInsecureValue
          : this.labelMicDeniedValue;
      case "NotFoundError":
      case "OverconstrainedError":
        return this.labelMicMissingValue;
      default:
        return window.isSecureContext === false
          ? this.labelMicInsecureValue
          : this.labelMicDeniedValue;
    }
  }

  togglePrelisten() {
    this.prelisten = this.prelistenTarget.checked;
    localStorage.setItem(PRELISTEN_KEY, this.prelisten ? "1" : "0");
  }

  hasAudio() {
    return this.referenceClips().length > 0;
  }

  referenceClips() {
    if (this.hasAudioUrlValue && this.audioUrlValue.length > 0) {
      return [{ url: this.audioUrlValue, stop_ms: this.audioStopValue }];
    }
    return [];
  }

  async playAudio() {
    for (const clip of this.referenceClips()) await this.playClip(clip);
  }

  playClip(clip) {
    return new Promise((resolve) => {
      const audio = new Audio(clip.url);
      this.player = audio;
      let settled = false;
      const done = () => {
        if (settled) return;
        settled = true;
        audio.pause();
        resolve();
      };

      const stop = Number(clip.stop_ms) || 0;
      if (stop > 0) {
        const limit = stop / 1000;
        audio.addEventListener("timeupdate", () => {
          if (audio.currentTime >= limit) done();
        });
        this.clipTimer = setTimeout(done, stop + REFERENCE_GRACE_MS);
      }
      audio.onended = done;
      audio.onerror = done;
      audio.play().catch(done);
    });
  }

  clearTimers() {
    clearTimeout(this.retryTimer);
  }

  async toggle() {
    if (this.recording) return this.requestStop();
    if (this.prelisten && this.hasAudio() && this.mode === "word") {
      await this.playAudio();
      if (this.gone) return;
      this.retryTimer = setTimeout(() => this.start(), 400);
      return;
    }
    await this.start();
  }

  requestStop() {
    if (!this.analyzer || !this.spoke) return this.stop();

    const now = performance.now();
    if (now - this.lastLoud < 150) {
      this.pendingStop = true;
      this.stopDeadline = now + 600;
      return;
    }
    this.stop();
  }

  async start() {
    if (this.recording || this.gone) return;
    this.primeMeter();
    try {
      this.stream = await navigator.mediaDevices.getUserMedia({ audio: true });
    } catch (error) {
      this.setStatus(this.micProblem(error));
      this.clearTimers();
      this.teardownMeter();
      return;
    }
    if (this.gone) return this.releaseMic();
    this.chunks = [];
    this.pendingStop = false;
    this.takes = 0;
    this.armed = false;
    this.inRun = false;
    this.wantTakes = this.repeatTarget();

    this.recorder = new MediaRecorder(this.stream);
    this.recorder.ondataavailable = (e) =>
      e.data.size && this.chunks.push(e.data);
    this.recorder.onstop = () => this.grade();
    this.recorder.start();
    this.recording = true;
    this.recordTarget.textContent = this.labelListeningValue;
    this.recordTarget.classList.add("bg-red-500", "text-white");
    this.renderCue();
    this.setStatus(this.takeStatus());
    this.armTimer = setTimeout(() => this.arm(), LEAD_IN_MS);
    this.startMeter();
  }

  arm() {
    if (!this.recording) return;
    this.armed = true;
    this.armedAt = performance.now();
    this.renderCue();
    this.setStatus(this.takeStatus());
  }

  repeatTarget() {
    const many = this.currentExpected().length;
    return many > 0 && many <= REPEAT_MAX_SYLLABLES ? TAKE_TARGET : 1;
  }

  renderCue() {
    if (this.hasHintTarget) this.hintTarget.hidden = this.recording;
    if (!this.hasCueTarget) return;
    this.cueTarget.replaceChildren();
    if (!this.recording) return;

    if (this.wantTakes < 2) {
      this.cueTarget.appendChild(this.stateDot());
      return;
    }

    for (let i = 0; i < this.wantTakes; i++) {
      this.cueTarget.appendChild(this.slot(i));
    }
    this.recordTarget.textContent = this.takes
      ? this.fill(this.labelTakesFinishValue)
      : this.labelListeningValue;
  }

  stateDot() {
    const dot = document.createElement("span");
    dot.className = `inline-block size-2.5 rounded-full transition-colors ${
      this.armed ? "bg-emerald-500 animate-pulse" : "bg-amber-400 animate-pulse"
    }`;
    return dot;
  }

  slot(index) {
    const done = index < this.takes;
    const next = index === this.takes;
    const box = document.createElement("span");
    box.className = [
      "inline-flex size-7 items-center justify-center rounded-lg border text-xs font-semibold tabular-nums transition-all",
      this.slotTone(done, next),
    ].join(" ");
    box.textContent = done ? "✓" : String(index + 1);
    return box;
  }

  slotTone(done, next) {
    if (done) return "border-emerald-500 bg-emerald-500 text-white";
    if (!next) return "border-border text-muted-foreground";

    return this.armed
      ? "animate-pulse border-emerald-500 text-emerald-600 ring-2 ring-emerald-500/30"
      : "animate-pulse border-amber-400 text-amber-600 ring-2 ring-amber-400/30";
  }

  fill(text) {
    return String(text || "")
      .replace("%{done}", String(this.takes))
      .replace("%{total}", String(this.wantTakes));
  }

  takeStatus() {
    if (!this.armed) return this.labelArmingValue;
    if (this.wantTakes < 2)
      return this.mode === "drill"
        ? this.drillPrompt()
        : this.labelRecordingValue;
    if (this.takes >= this.wantTakes)
      return this.fill(this.labelTakesFullValue);
    if (this.takes > 0) return this.fill(this.labelTakesDoneValue);
    return this.fill(this.labelRepeatHintValue);
  }

  stop() {
    if (!this.recording) return;
    this.recording = false;
    clearTimeout(this.armTimer);
    this.teardownMeter();
    this.renderCue();
    this.recorder?.stop();
    this.stream?.getTracks().forEach((t) => t.stop());
    this.recordTarget.textContent = this.labelRecordValue;
    this.recordTarget.classList.remove("bg-red-500", "text-white");
  }

  primeMeter() {
    try {
      this.audioCtx ||= new (
        window.AudioContext || window.webkitAudioContext
      )();
      this.audioCtx.resume().catch(() => {});
    } catch {
      this.audioCtx = null;
    }
  }

  startMeter() {
    this.meterRan = false;
    try {
      this.audioCtx ||= new (
        window.AudioContext || window.webkitAudioContext
      )();
      const source = this.audioCtx.createMediaStreamSource(this.stream);
      this.analyzer = this.audioCtx.createAnalyser();
      this.analyzer.fftSize = 1024;
      source.connect(this.analyzer);
      this.buf = new Float32Array(this.analyzer.fftSize);
      this.startedAt = performance.now();
      this.lastLoud = this.startedAt;
      this.spoke = false;
      this.meterRan = true;
      this.meter = setInterval(() => this.tick(), 60);
    } catch {
      this.maxTimer = setTimeout(() => this.stop(), this.maxMsValue);
    }
  }

  tick() {
    if (!this.analyzer) return;
    this.analyzer.getFloatTimeDomainData(this.buf);
    let sum = 0;
    for (let i = 0; i < this.buf.length; i++) sum += this.buf[i] * this.buf[i];
    const rms = Math.sqrt(sum / this.buf.length);
    const now = performance.now();
    const loud = rms > SPEECH_RMS;
    if (loud) {
      this.spoke = true;
      this.lastLoud = now;
      if (this.armed && !this.inRun) {
        this.inRun = true;
        this.runFrom = now;
      }
    }
    const silentFor = now - this.lastLoud;
    const elapsed = now - this.startedAt;
    if (this.inRun && silentFor > TAKE_GAP_MS) {
      this.inRun = false;
      if (this.lastLoud - this.runFrom >= TAKE_MIN_MS) {
        this.takes += 1;
        this.renderCue();
        this.setStatus(this.takeStatus());
      }
    }
    if (this.pendingStop && (silentFor > 180 || now > this.stopDeadline))
      return this.stop();
    if (!this.spoke) {
      if (elapsed > NO_SPEECH_MS) this.stop();
      return;
    }
    if (this.takes >= this.wantTakes && silentFor > TAKE_SETTLE_MS)
      return this.stop();
    if (silentFor > this.patience() || elapsed > this.ceiling()) this.stop();
  }

  patience() {
    return this.wantTakes > 1
      ? Math.max(this.silenceMsValue, TAKE_PATIENCE_MS)
      : this.silenceMsValue;
  }

  ceiling() {
    return this.maxMsValue * this.wantTakes + LEAD_IN_MS;
  }

  teardownMeter() {
    clearInterval(this.meter);
    clearTimeout(this.maxTimer);
    this.analyzer = null;
    if (this.audioCtx) {
      this.audioCtx.close().catch(() => {});
      this.audioCtx = null;
    }
  }

  currentExpected() {
    return this.expectedValue;
  }

  async grade() {
    if (this.meterRan && !this.spoke) {
      this.setStatus(this.labelSilenceValue);
      return;
    }
    this.setStatus(this.labelGradingValue);
    const recorded = new Blob(this.chunks, {
      type: this.recorder.mimeType || "audio/webm",
    });
    this.keepTake(recorded);
    let wav;
    try {
      wav = await toWav(recorded);
    } catch {
      this.setStatus(this.labelErrorValue);
      return;
    }
    const expected = this.currentExpected();
    const form = new FormData();
    form.append("audio", wav, "utterance.wav");
    form.append("tonal", this.tonalValue ? "true" : "false");
    form.append("locale", document.documentElement.lang);
    form.append("expected", JSON.stringify(expected));
    form.append("takes", String(Math.max(this.takes, 1)));
    form.append("text", expected.map((s) => s.char).join(""));
    if (this.hasLexemeIdValue) form.append("lexeme_id", this.lexemeIdValue);
    try {
      const headers = {};
      const token = csrfToken();
      if (token) headers["X-CSRF-Token"] = token;
      const res = await postGrade(this.gradeUrlValue, form, headers, () =>
        this.setStatus(this.labelQueuedValue),
      );
      if (!res.ok) {
        if (res.status === 503) return this.unavailable();
        if (res.status === 429) {
          this.setStatus(this.labelBusyValue);
          return;
        }
        if (res.status === 422) {
          this.setStatus(this.labelSilenceValue);
          return;
        }
        this.setStatus(this.labelErrorValue);
        return;
      }
      this.handleResult(await res.json());
    } catch {
      this.setStatus(this.labelNetworkValue);
    }
  }

  handleResult(result) {
    this.setStatus(this.heardNote(result));
    if (this.mode === "drill") return this.handleDrillResult(result);

    this.renderWord(result);
    if (this.allGreen(result)) return this.finish();

    const wrong = result.syllables
      .map((s, i) => (s && s.level === "green" ? -1 : i))
      .filter((i) => i >= 0);
    if (this.expectedValue.length > 1 && wrong.length > 0)
      return this.enterDrill(wrong);
    this.retryWord();
  }

  heardNote(result) {
    const heard = Number(result && result.takes);
    if (!(heard > 1) || !this.labelHeardTakesValue) return "";

    return this.labelHeardTakesValue.replace("%{count}", String(heard));
  }

  allGreen(result) {
    const list = result.syllables || [];
    return list.length > 0 && list.every((s) => s && s.level === "green");
  }

  retryWord() {
    this.setStatus(this.labelRetryValue);
  }

  enterDrill(wrongIndices) {
    this.mode = "drill";
    this.drillQueue = wrongIndices;
    this.drillCursor = 0;
    this.drillTries = 0;
    this.startDrillStep();
  }

  startDrillStep() {
    if (this.drillCursor >= this.drillQueue.length) return this.finish();
    this.drillIndex = this.drillQueue[this.drillCursor];
    this.drillTries = 0;
    this.highlightDrill();
    this.setStatus(this.drillPrompt());
  }

  handleDrillResult(result) {
    this.renderWord(result);
    this.highlightDrill();
    const syllable = result.syllables[this.drillIndex];
    if (syllable && syllable.level === "green") {
      this.drillCursor += 1;
      this.startDrillStep();
      return;
    }
    this.drillTries += 1;
    if (this.drillTries >= MAX_DRILL_TRIES) {
      this.setStatus(this.labelDrillSkipValue);
      this.drillCursor += 1;
      this.retryTimer = setTimeout(() => this.startDrillStep(), 1200);
    }
  }

  drillPrompt() {
    const target = this.expectedValue[this.drillIndex];
    return `${this.labelDrillValue}: ${target.char} (${target.pinyin})`;
  }

  finish() {
    this.mode = "word";
  }

  highlightDrill() {
    this.syllableTargets.forEach((el, i) => {
      el.classList.toggle("ring-2", i === this.drillIndex);
      el.classList.toggle("ring-amber-500", i === this.drillIndex);
    });
  }

  paint(el, syllable) {
    const fill = el.querySelector("[data-role=fill]");
    const score = el.querySelector("[data-role=score]");
    const parts = el.querySelector("[data-role=parts]");
    const slips = el.querySelector("[data-role=slips]");

    el.style.borderColor = "";
    if (parts) parts.replaceChildren();
    if (slips) slips.replaceChildren();
    el.disabled = !syllable || syllable.unavailable === true;
    if (!syllable || syllable.overall == null) {
      if (fill) fill.style.height = "0";
      if (score) score.textContent = "";
      return;
    }

    const color = LEVELS[syllable.level] || LEVELS.gray;
    el.style.borderColor = color;
    if (fill) {
      fill.style.height = `${Math.max(4, syllable.fill || 0)}%`;
      fill.style.backgroundColor = color;
      fill.style.opacity = syllable.level === "dark" ? "0.35" : "0.22";
    }
    if (score) {
      score.textContent = syllable.rejected ? "?" : syllable.overall;
      score.style.color = color;
    }
    if (parts) this.paintBars(parts, syllable.parts || []);
    if (slips) this.paintSlips(slips, syllable, color);
  }

  paintSlips(container, syllable, color) {
    const slips = (syllable.slips || []).slice(0, 2);
    if (slips.length === 0 && syllable.level !== "green") {
      const weak = this.weakestPart(syllable);
      if (weak) slips.push(weak);
    }
    slips.forEach((slip) => {
      const zhuyin = this.span(
        slip.zhuyin,
        "block whitespace-nowrap text-xs font-semibold leading-none",
        { lang: "zh-TW" },
      );
      zhuyin.style.color = color;
      container.appendChild(zhuyin);
      if (slip.pinyin)
        container.appendChild(
          this.span(
            slip.pinyin,
            "pinyin block whitespace-nowrap text-xs leading-none text-muted-foreground",
          ),
        );
    });
  }

  weakestPart(syllable) {
    const part = (syllable.parts || [])
      .filter(
        (p) =>
          p.score != null &&
          p.zhuyin &&
          p.id !== "timbre" &&
          !["green", "none", "gray"].includes(p.level),
      )
      .sort((a, b) => a.score - b.score)[0];
    if (!part) return null;

    const pinyin = ["initial", "tone"].includes(part.id) ? part.pinyin : null;
    return { zhuyin: part.zhuyin, pinyin };
  }

  paintBars(container, parts) {
    const ordered = PART_ORDER.map((id) =>
      parts.find((p) => p.id === id),
    ).filter(Boolean);

    ordered.forEach((part) => {
      const bar = document.createElement("span");
      bar.className = "w-1 rounded-sm";
      bar.style.height =
        part.score == null
          ? "2px"
          : `${Math.max(2, Math.round(part.score * 0.12))}px`;
      bar.style.backgroundColor = LEVELS[part.level] || LEVELS.gray;
      bar.style.opacity = part.score == null ? "0.35" : "1";
      bar.title = `${part.label}${part.zhuyin ? ` ${part.zhuyin}` : ""}: ${part.score ?? "—"}`;
      container.appendChild(bar);
    });
  }

  renderWord(result) {
    this.syllableTargets.forEach((el, i) =>
      this.paint(el, result.syllables[i]),
    );
    this.lastResult = result;
    this.renderSummary(result);
    this.renderDetails(result);
  }

  renderSummary(result) {
    if (!this.hasSummaryTarget || result.overall == null) return;

    this.summaryTarget.hidden = false;
    const color = LEVELS[result.overall_level] || LEVELS.gray;
    this.overallTarget.textContent = result.overall;
    this.ringTarget.setAttribute(
      "stroke-dasharray",
      `${Math.max(0, Math.min(100, result.overall))} 100`,
    );
    this.ringTarget.style.stroke = color;

    this.meterTargets.forEach((meter) => {
      const kind = meter.dataset.kind;
      const value = result[kind];
      const bar = meter.querySelector("[data-role=bar]");
      const label = meter.querySelector("[data-role=value]");
      label.textContent = value == null ? "—" : value;
      bar.style.width = `${value == null ? 0 : Math.max(2, value)}%`;
      bar.style.backgroundColor =
        LEVELS[result[`${kind}_level`]] || LEVELS.gray;
    });
  }

  renderDetails(result) {
    if (!this.hasDetailTarget) return;
    const syllables = result.syllables || [];
    const cards = syllables.map((s, i) => s && this.detailCard(s, i));
    const worst = this.worstIndex(syllables);
    if (worst != null && cards[worst]) cards[worst].open = true;
    const summary = this.utteranceCard(result);
    const shown = cards.filter(Boolean);
    this.detailTarget.replaceChildren(
      ...(summary ? [summary, ...shown] : shown),
    );
  }

  worstIndex(syllables) {
    let worst = null;
    syllables.forEach((s, i) => {
      if (!s || s.overall == null || s.level === "green") return;
      if (worst == null || s.overall < syllables[worst].overall) worst = i;
    });
    return worst;
  }

  openSyllable(event) {
    const index = event.currentTarget.dataset.index;
    const card = this.detailTarget?.querySelector(
      `details[data-index="${index}"]`,
    );
    if (!card) return;
    card.open = true;
    card.scrollIntoView({ behavior: scrollBehavior(), block: "nearest" });
  }

  utteranceCard(result) {
    const rows = [
      this.verdictRow(this.labelFlowTitleValue, result.flow, true),
      this.verdictRow(this.labelReadTitleValue, result.read, false),
    ].filter(Boolean);
    if (rows.length === 0) return null;

    const box = document.createElement("section");
    box.className = "space-y-3 rounded-2xl border border-border bg-card p-4";
    rows.forEach((row) => box.appendChild(row));
    return box;
  }

  verdictRow(title, block, whenSettled) {
    if (!block) return null;
    const settled = String(block.code || "").endsWith(".ok");
    if (settled && !whenSettled) return null;

    const color = settled ? LEVELS.green : LEVELS.amber;
    const row = document.createElement("div");
    row.className = "space-y-1";

    const head = document.createElement("div");
    head.className = "flex items-baseline justify-between gap-3";
    head.appendChild(this.span(title, "text-sm font-medium"));
    if (block.score != null) {
      const score = this.span(
        String(block.score),
        "text-lg font-bold tabular-nums",
      );
      score.style.color = color;
      head.appendChild(score);
    }
    row.appendChild(head);

    if (block.note) row.appendChild(this.span(block.note, "block text-sm"));
    if (block.advice)
      row.appendChild(
        this.span(block.advice, "block text-sm text-muted-foreground"),
      );
    return row;
  }

  detailCard(syllable, index) {
    const card = document.createElement("details");
    card.className = "group rounded-2xl border border-border bg-card";
    card.dataset.index = index;

    const summary = document.createElement("summary");
    summary.className =
      "cursor-pointer list-none p-4 [&::-webkit-details-marker]:hidden";
    summary.appendChild(this.detailHeader(syllable));
    card.appendChild(summary);

    const box = document.createElement("div");
    box.className = "space-y-3 px-4 pb-4";
    card.appendChild(box);

    if (syllable.unavailable) {
      box.appendChild(this.note(this.labelNoTemplateValue));
      return card;
    }

    if (syllable.contour) box.appendChild(this.toneChart(syllable));
    box.appendChild(this.partsGrid(syllable));

    const worst = (syllable.parts || [])
      .filter((p) => p.problem)
      .sort((a, b) => (a.score ?? 101) - (b.score ?? 101))[0];
    if (worst) box.appendChild(this.fixBlock(worst));
    (syllable.advisories || []).forEach((a) =>
      box.appendChild(this.note(a.note)),
    );
    if (syllable.diagnostics) box.appendChild(this.diagnosticsBlock(syllable));

    return card;
  }

  diagnosticsBlock(syllable) {
    const box = document.createElement("details");
    box.className = "mt-1 text-xs text-muted-foreground/70";

    const summary = document.createElement("summary");
    summary.className =
      "cursor-pointer select-none opacity-60 hover:opacity-100";
    summary.textContent = this.labelDetailsValue || "Details";
    box.appendChild(summary);

    const pre = document.createElement("pre");
    pre.className =
      "mt-2 overflow-x-auto whitespace-pre font-mono leading-snug";
    pre.textContent = this.imprint(syllable);

    const row = document.createElement("div");
    row.className = "mt-2 flex items-start gap-2";
    row.appendChild(pre);
    row.appendChild(this.copyButton(pre));
    box.appendChild(row);

    return box;
  }

  copyButton(source) {
    const button = document.createElement("button");
    button.type = "button";
    button.className =
      "shrink-0 rounded border border-border px-1.5 py-0.5 opacity-50 transition hover:opacity-100";
    button.textContent = "⧉";
    button.title = this.labelCopyValue || "Copy";
    button.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(source.textContent);
        button.textContent = "✓";
      } catch {
        button.textContent = "✗";
      }
      setTimeout(() => (button.textContent = "⧉"), 1200);
    });
    return button;
  }

  voiceLine(voice, n) {
    if (!voice || !voice.calibrated) return "Ω 0";

    const [low, mid, high] = voice.f0 || [];
    return (
      `Ω ${voice.tone ? "2" : "1"} ${n(low, 0)}·${n(mid, 0)}·${n(high, 0)}` +
      ` ${n(voice.f3, 0)}·${n(voice.warp, 2)} ${voice.tones}/4` +
      ` ${voice.span == null ? "—" : n(voice.span, 1)}·${voice.excursion == null ? "—" : n(voice.excursion, 1)}` +
      ` ${voice.frames}/${voice.attempts}`
    );
  }

  imprint(syllable) {
    const { voice, signal, template, axes, fields } = syllable.diagnostics;
    const n = (v, d) => {
      if (v == null) return "—";
      const x = Number(v);
      const digits =
        d != null ? d : Math.abs(x) >= 10 ? 0 : Math.abs(x) >= 1 ? 1 : 2;
      return x
        .toFixed(digits)
        .replace(/(\.\d*?)0+$/, "$1")
        .replace(/\.$/, "")
        .replace("-", "−");
    };
    const sgn = (v) =>
      v == null ? "—" : (v < 0 ? "−" : "+") + Math.abs(v).toFixed(2);

    const head =
      `${syllable.char || ""}/${syllable.key} ⟦${syllable.overall ?? "—"}⟧${LEVEL_MARK[syllable.level] || "?"}` +
      `  Σ ${n(signal.duration_ms, 0)}/${n(signal.voiced_ms, 0)}/${n(signal.f0_ref_hz, 0)}${signal.f0_folded ? "^" : ""}` +
      `${signal.register == null ? "" : `/${sgn(signal.register)}`}` +
      `  q7${signal.vot_ms == null ? "—" : n(signal.vot_ms, 0)}${signal.vot_reliable ? "+" : "-"}` +
      `${signal.lead_ms == null ? "" : `  q2 ${n(signal.lead_ms, 0)}`}` +
      `${signal.takes > 1 ? `  ×${signal.takes}` : ""}` +
      `  τ${STYLE_MARK[template.style] || "s?"}·${template.tokens}/${template.speakers}·${CONF_MARK[template.confidence] || "?"}`;

    const axisLine =
      "Α " +
      axes
        .map(
          (a) =>
            `${AXIS_MARK[a.id] || a.id[0].toUpperCase()}${sgn(a.z)}⟨${a.score}⟩${this.codeTag(a.code)}`,
        )
        .join(" ");

    const rows = fields
      .filter((f) => f.z != null)
      .sort((a, b) => Math.abs(b.z) - Math.abs(a.z))
      .slice(0, 8)
      .map(
        (f) =>
          `${FIELD_MARK[f.field] || f.field.slice(0, 3)} ${n(f.value)}|${n(f.norm)}±${n(f.sigma)} ${sgn(f.z)}`,
      );

    const lines = [this.voiceLine(voice, n), head, axisLine];
    const curve =
      syllable.contour &&
      this.sparkPair(syllable.contour.curve, syllable.contour.reference);
    if (curve) lines.push(`Κ ε${curve[0]}\n  ρ${curve[1]}`);
    if (rows.length) lines.push("Φ " + rows.join("  "));

    return lines.join("\n");
  }

  codeTag(code) {
    if (!code) return "·";
    if (code.endsWith(".ok")) return "·";
    return CODE_MARK[code] || code.split(".").pop().slice(0, 4);
  }

  sparkPair(mine, reference) {
    if (!mine || !reference || !mine.length) return null;
    const all = mine.concat(reference);
    const lo = Math.min(...all);
    const span = Math.max(...all) - lo || 1;
    const draw = (v) =>
      BARS[
        Math.min(
          BARS.length - 1,
          Math.max(0, Math.round(((v - lo) / span) * (BARS.length - 1))),
        )
      ];
    return [mine.map(draw).join(""), reference.map(draw).join("")];
  }

  detailHeader(syllable) {
    const row = document.createElement("div");
    row.className = "flex items-baseline justify-between gap-3";

    const left = document.createElement("div");
    left.className = "flex items-baseline gap-2";
    const chevron = this.span(
      "›",
      "inline-block text-muted-foreground transition-transform group-open:rotate-90",
    );
    left.appendChild(chevron);
    left.appendChild(this.span(syllable.char, "text-2xl", { lang: "zh-TW" }));
    left.appendChild(this.span(syllable.zhuyin, "text-sm font-medium"));
    left.appendChild(
      this.span(syllable.pinyin, "pinyin text-xs text-muted-foreground"),
    );
    row.appendChild(left);

    const right = document.createElement("div");
    right.className = "text-right";
    const score = this.span(
      syllable.overall == null ? "—" : String(syllable.overall),
      "text-xl font-bold tabular-nums",
    );
    score.style.color = LEVELS[syllable.level] || LEVELS.gray;
    right.appendChild(score);
    const aside = syllable.rejected
      ? this.labelNotRecognizedValue
      : syllable.sounded_like;
    if (aside)
      right.appendChild(
        this.span(aside, "block text-xs text-muted-foreground"),
      );
    row.appendChild(right);

    return row;
  }

  partsGrid(syllable) {
    const wrap = document.createElement("div");
    wrap.className = "space-y-1.5";
    wrap.appendChild(
      this.span(
        this.labelPartsTitleValue,
        "block text-xs uppercase tracking-wide text-muted-foreground",
      ),
    );

    const grid = document.createElement("div");
    grid.className = "grid grid-cols-4 gap-1.5";

    const parts = (syllable.parts || [])
      .slice()
      .sort((a, b) => PART_ORDER.indexOf(a.id) - PART_ORDER.indexOf(b.id));
    parts.forEach((part) => grid.appendChild(this.partCell(part)));
    wrap.appendChild(grid);
    return wrap;
  }

  partCell(part) {
    const cell = document.createElement("div");
    const color = LEVELS[part.level] || LEVELS.gray;
    cell.className =
      "relative overflow-hidden rounded-lg border px-1.5 py-1.5 text-center";
    cell.style.borderColor = part.level === "none" ? "" : color;
    cell.title = [part.label, part.ipa && `/${part.ipa}/`, part.cue]
      .filter(Boolean)
      .join(" · ");

    if (part.score != null) {
      const fill = document.createElement("div");
      fill.className = "pointer-events-none absolute inset-x-0 bottom-0";
      fill.style.height = `${Math.max(3, part.score)}%`;
      fill.style.backgroundColor = color;
      fill.style.opacity = part.level === "dark" ? "0.35" : "0.18";
      cell.appendChild(fill);
    }

    const inner = document.createElement("div");
    inner.className = "relative space-y-0.5";
    inner.appendChild(
      this.span(
        this.partTitle(part),
        "block text-xs uppercase tracking-wide text-muted-foreground",
      ),
    );
    inner.appendChild(
      this.span(part.zhuyin || "—", "block text-base font-semibold", {
        lang: "zh-TW",
      }),
    );

    if (part.score == null) {
      const why =
        part.level === "none"
          ? this.labelNoPartValue
          : this.labelNotMeasuredValue;
      inner.appendChild(this.span(why, "block text-xs text-muted-foreground"));
    } else {
      const line = this.span(
        String(part.score),
        "block text-sm font-bold tabular-nums",
      );
      line.style.color = color;
      inner.appendChild(line);
      inner.appendChild(
        this.span(
          this.labelWeightValue.replace("%{percent}", part.weight),
          "block text-xs text-muted-foreground",
        ),
      );
    }

    cell.appendChild(inner);
    return cell;
  }

  partTitle(part) {
    const sound =
      part.id === "tone"
        ? [part.zhuyin, part.pinyin]
        : [part.zhuyin, part.ipa && `/${part.ipa}/`];
    return [part.label, ...sound.filter(Boolean)].join(" ");
  }

  fixBlock(part) {
    const box = document.createElement("div");
    box.className = "space-y-1 rounded-lg bg-muted/60 px-3 py-2";
    const head = document.createElement("div");
    head.className =
      "flex items-baseline gap-2 text-xs uppercase tracking-wide text-muted-foreground";
    head.appendChild(this.span(this.labelFixTitleValue, ""));
    head.appendChild(
      this.span(this.partTitle(part), "font-semibold text-foreground", {
        lang: "zh-TW",
      }),
    );
    box.appendChild(head);
    box.appendChild(this.span(part.problem, "block text-sm font-medium"));
    if (part.advice) box.appendChild(this.span(part.advice, "block text-sm"));
    if (part.cue)
      box.appendChild(
        this.span(part.cue, "block text-xs text-muted-foreground"),
      );
    return box;
  }

  note(text) {
    return this.span(text, "block text-xs text-muted-foreground");
  }

  strayRuns(curve, lows, highs) {
    const runs = [];
    let run = [];
    curve.forEach((v, i) => {
      if (v < lows[i] - 0.01 || v > highs[i] + 0.01) {
        if (!run.length && i) run.push(i - 1);
        run.push(i);
        return;
      }
      if (run.length) {
        run.push(i);
        runs.push(run);
        run = [];
      }
    });
    if (run.length > 1) runs.push(run);
    return runs;
  }

  toneChart(syllable) {
    const { sigma, register } = syllable.contour;
    const spoken = register?.actual ?? 0;
    const wanted = register?.norm ?? 0;
    const curve = syllable.contour.curve.map((v) => v + spoken);
    const reference = syllable.contour.reference.map((v) => v + wanted);
    const w = 260;
    const h = 88;
    const pad = 6;
    const left = 16;

    const band = syllable.contour.band;
    const lows = band
      ? band.map((edge) => edge[0] + wanted)
      : reference.map((v, i) => v - (sigma[i] || 0));
    const highs = band
      ? band.map((edge) => edge[1] + wanted)
      : reference.map((v, i) => v + (sigma[i] || 0));
    const min = Math.min(...curve, ...lows) - 0.5;
    const max = Math.max(...curve, ...highs) + 0.5;
    const span = Math.max(max - min, 2);

    const x = (i, n) => left + (i * (w - left - pad)) / (n - 1);
    const y = (v) => pad + (h - 2 * pad) * (1 - (v - min) / span);
    const path = (values) =>
      values
        .map(
          (v, i) =>
            `${i ? "L" : "M"}${x(i, values.length).toFixed(1)},${y(v).toFixed(1)}`,
        )
        .join(" ");

    const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    svg.setAttribute("viewBox", `0 0 ${w} ${h}`);
    svg.setAttribute("class", "w-full");
    svg.setAttribute("role", "img");

    const bandPoints = [
      ...highs.map(
        (v, i) => `${x(i, highs.length).toFixed(1)},${y(v).toFixed(1)}`,
      ),
      ...lows
        .map((v, i) => `${x(i, lows.length).toFixed(1)},${y(v).toFixed(1)}`)
        .reverse(),
    ].join(" ");

    const step = span > 14 ? 4 : span > 7 ? 2 : 1;
    for (let v = Math.ceil(min / step) * step; v <= max; v += step) {
      svg.appendChild(
        this.svgNode("line", {
          x1: left,
          x2: w - pad,
          y1: y(v).toFixed(1),
          y2: y(v).toFixed(1),
          stroke: "currentColor",
          "stroke-opacity": v === 0 ? "0.25" : "0.08",
          "stroke-width": "1",
        }),
      );
      const tick = this.svgNode("text", {
        x: 2,
        y: (y(v) + 3).toFixed(1),
        "font-size": "8",
        fill: "currentColor",
        "fill-opacity": "0.45",
      });
      tick.textContent = v > 0 ? `+${v}` : `${v}`;
      svg.appendChild(tick);
    }

    svg.appendChild(
      this.svgNode("polygon", {
        points: bandPoints,
        fill: "currentColor",
        "fill-opacity": "0.12",
      }),
    );
    svg.appendChild(
      this.svgNode("path", {
        d: path(reference),
        fill: "none",
        stroke: "currentColor",
        "stroke-width": "1.5",
        "stroke-dasharray": "4 3",
        "stroke-opacity": "0.65",
      }),
    );
    this.strayRuns(curve, lows, highs).forEach((run) => {
      svg.appendChild(
        this.svgNode("path", {
          d: run
            .map(
              (i, k) =>
                `${k ? "L" : "M"}${x(i, curve.length).toFixed(1)},${y(curve[i]).toFixed(1)}`,
            )
            .join(" "),
          fill: "none",
          stroke: LEVELS.red,
          "stroke-width": "5",
          "stroke-linecap": "round",
          "stroke-linejoin": "round",
          "stroke-opacity": "0.35",
        }),
      );
    });
    svg.appendChild(
      this.svgNode("path", {
        d: path(curve),
        fill: "none",
        stroke: LEVELS[this.toneLevel(syllable)] || LEVELS.gray,
        "stroke-width": "2.5",
        "stroke-linecap": "round",
        "stroke-linejoin": "round",
      }),
    );

    const wrap = document.createElement("div");
    wrap.className = "space-y-1 text-muted-foreground";
    wrap.appendChild(svg);
    wrap.appendChild(
      this.span(
        register ? this.labelChartRangeValue : this.labelChartHintValue,
        "block text-xs",
      ),
    );
    return wrap;
  }

  toneLevel(syllable) {
    return (
      (syllable.parts || []).find((p) => p.id === "tone")?.level ||
      syllable.level
    );
  }

  svgNode(name, attrs) {
    const node = document.createElementNS("http://www.w3.org/2000/svg", name);
    Object.entries(attrs).forEach(([k, v]) => node.setAttribute(k, v));
    return node;
  }

  span(text, className, attrs = {}) {
    const el = document.createElement("span");
    el.className = className;
    el.textContent = text ?? "";
    Object.entries(attrs).forEach(([k, v]) => el.setAttribute(k, v));
    return el;
  }

  setStatus(text) {
    if (this.hasStatusTarget) this.statusTarget.textContent = text;
  }
}
