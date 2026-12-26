export const HISTORY_KEY = "exams.history";
export const HISTORY_LIMIT = 20;
export const PENDING_KEY = "exams.pending";
export const PENDING_TTL_MS = 24 * 60 * 60 * 1000;
export const OUTBOX_KEY = "exams.outbox";
export const OUTBOX_LIMIT = 50;

const BARE_PART_TITLE = /^第[一二三四五六七八九十]+部分(?:\s*Part\s+\w+)?$/i;

export const partTitle = (title) =>
  BARE_PART_TITLE.test(String(title || "").trim()) ? "" : String(title || "");

export const attemptKey = (slug) => `exams.attempt.${slug}`;

export function groupsOf(bundle) {
  const groups = [];
  bundle.parts.forEach((part, partIndex) => {
    for (const group of part.groups) {
      groups.push({
        index: groups.length,
        partIndex,
        part,
        group,
        numbers: group.items.map((item) => item.n),
      });
    }
  });
  return groups;
}

export function listeningSchedule(bundle, { adaptive = false } = {}) {
  const steps = [];
  const clip = (name, details) =>
    steps.push({ kind: "clip", clip: name, ...details });

  (bundle.opening_clips || []).forEach((name, slot) =>
    clip(name, { phase: "opening", part: null, group: null, slot }),
  );

  let groupIndex = 0;
  bundle.parts.forEach((part, partIndex) => {
    (part.intro?.clips || []).forEach((name, slot) =>
      clip(name, { phase: "intro", part: partIndex, group: null, slot }),
    );

    const gap = Math.max(0, Number(part.pause_seconds) || 0);
    const after = Math.max(
      0,
      Number(part.pause_after_seconds ?? part.pause_seconds) || 0,
    );
    for (const group of part.groups) {
      const inClip = Boolean(group.pause_in_clip);
      const plays = group.repeat_in_clip
        ? 1
        : Math.max(1, Number(part.plays) || 1);
      const names = group.clips || [];
      for (let play = 1; play <= plays; play += 1) {
        const last = play === plays;
        names.forEach((name, slot) =>
          clip(name, {
            phase: "group",
            part: partIndex,
            group: groupIndex,
            play,
            plays,
            slot,
            answerTail:
              adaptive && inClip && last && slot === names.length - 1
                ? after
                : null,
          }),
        );
        const seconds = inClip ? 0 : last ? after : gap;
        if (seconds > 0)
          steps.push({
            kind: adaptive && last ? "answer" : "pause",
            seconds,
            part: partIndex,
            group: groupIndex,
            play,
          });
      }
      if (adaptive)
        steps.push({
          kind: "lock",
          part: partIndex,
          group: groupIndex,
          play: plays + 1,
        });
      groupIndex += 1;
    }
  });

  (bundle.closing_clips || []).forEach((name, slot) =>
    clip(name, { phase: "closing", part: null, group: null, slot }),
  );
  return steps;
}

const SECTION = { opening: 0, closing: 2 };
const ORDER = { clip: 0, pause: 1, answer: 1, lock: 2 };

export function stepMark(step) {
  return [
    SECTION[step.phase] ?? 1,
    step.part ?? 0,
    step.phase === "intro" ? 0 : 1,
    step.group ?? 0,
    step.play ?? 0,
    ORDER[step.kind] ?? 0,
    step.slot ?? 0,
  ];
}

function compareMarks(a, b) {
  for (let i = 0; i < Math.max(a.length, b.length); i += 1) {
    const difference = (Number(a[i]) || 0) - (Number(b[i]) || 0);
    if (difference) return difference;
  }
  return 0;
}

export function resumeIndex(steps, reached) {
  if (!Array.isArray(reached)) return 0;
  const index = steps.findIndex(
    (step) => compareMarks(stepMark(step), reached) >= 0,
  );
  return index === -1 ? steps.length : index;
}

export function resumeOffset(step, cursor) {
  if (!step || !cursor || !Array.isArray(cursor.mark)) return 0;
  if (compareMarks(stepMark(step), cursor.mark) !== 0) return 0;
  if ((step.clip ?? null) !== (cursor.clip ?? null)) return 0;
  return Math.max(0, Number(cursor.at) || 0);
}

export function nextClipAfter(steps, index) {
  for (let i = index + 1; i < steps.length; i += 1)
    if (steps[i].kind === "clip") return steps[i].clip;
  return null;
}

export function mark(bundle, answers) {
  const key = bundle.key || {};
  const items = [];
  const parts = bundle.parts.map((part) => {
    let correct = 0;
    let total = 0;
    for (const group of part.groups) {
      for (const item of group.items) {
        const expected = key[String(item.n)] ?? null;
        const given = answers[String(item.n)] ?? null;
        const right = expected !== null && given === expected;
        items.push({ n: item.n, given, expected, correct: right });
        total += 1;
        if (right) correct += 1;
      }
    }
    return { id: part.id, title: part.title, correct, total };
  });
  return {
    raw: items.filter((item) => item.correct).length,
    total: items.length,
    parts,
    items,
  };
}

export function scaled(scale, raw) {
  const table = scale?.table;
  if (!Array.isArray(table) || table.length === 0) return null;

  const row = table
    .filter(([points]) => points <= raw)
    .sort((a, b) => b[0] - a[0])[0];
  const score = row ? row[1] : null;
  const thresholds = scale.thresholds || [];
  const reached = thresholds
    .filter((entry) => score !== null && score >= entry.min)
    .sort((a, b) => b.min - a.min)[0];
  return {
    score,
    max: scale.max ?? null,
    level: reached?.level ?? null,
    leveled: thresholds.length > 0,
  };
}

export function withEdition(bundle, code) {
  const edition = bundle.editions?.[code];
  const own = edition && !edition.base ? edition : null;
  const base = bundle.audio || "";
  const at = (folder, name) => (folder ? `${folder}/${name}` : name);
  const shared = (name) =>
    own?.clips?.[name] ? at(own.audio, own.clips[name]) : at(base, name);
  const local = (names, fallback) =>
    own && names
      ? names.map((name) => at(own.audio, name))
      : (fallback || []).map((name) => at(base, name));

  const copy = structuredClone(bundle);
  copy.edition = own ? code : null;
  const overrides = own?.item_overrides || {};
  copy.opening_clips = local(own?.opening_clips, bundle.opening_clips);
  copy.closing_clips = local(own?.closing_clips, bundle.closing_clips);
  for (const part of copy.parts) {
    const intro = own?.intros?.[String(part.id)];
    if (intro)
      part.intro = {
        ...intro,
        clips: (intro.clips || []).map((name) => at(own.audio, name)),
      };
    else if (part.intro)
      part.intro.clips = (part.intro.clips || []).map((name) => at(base, name));
    for (const group of part.groups) {
      for (const item of group.items) {
        const override = overrides[String(item.n)];
        if (!override) continue;
        if (override.stem) item.stem = { ...item.stem, ...override.stem };
        item.options = item.options.map((option) =>
          override.options?.[option.k]
            ? { ...option, ...override.options[option.k] }
            : option,
        );
      }
      group.clips = (group.clips || []).map(shared);
      if (group.timeline)
        group.timeline = group.timeline.map((entry) => ({
          ...entry,
          clip: shared(entry.clip),
        }));
    }
  }
  return copy;
}

export function secondsLeft(deadline, now = Date.now()) {
  return Math.max(0, Math.ceil((deadline - now) / 1000));
}

export function clock(seconds) {
  const whole = Math.max(0, Math.floor(seconds));
  const minutes = Math.floor(whole / 60);
  return `${minutes}:${String(whole % 60).padStart(2, "0")}`;
}

export function readStore(key, fallback = null) {
  try {
    const raw = localStorage.getItem(key);
    return raw ? JSON.parse(raw) : fallback;
  } catch {
    return fallback;
  }
}

export function writeStore(key, value) {
  try {
    if (value === null || value === undefined) localStorage.removeItem(key);
    else localStorage.setItem(key, JSON.stringify(value));
  } catch {}
}

export function history() {
  const stored = readStore(HISTORY_KEY, {});
  return stored && typeof stored === "object" ? stored : {};
}

export function remember(slug, entry) {
  const all = history();
  all[slug] = [entry, ...(all[slug] || [])].slice(0, HISTORY_LIMIT);
  writeStore(HISTORY_KEY, all);
  return all[slug];
}

export function best(entries) {
  return (entries || []).reduce(
    (top, entry) => (!top || entry.raw > top.raw ? entry : top),
    null,
  );
}

export function keepPending(slug, answers, now = Date.now()) {
  writeStore(PENDING_KEY, { slug, answers, at: now });
}

export function takePending(slug, now = Date.now()) {
  const pending = readStore(PENDING_KEY);
  if (!pending || typeof pending !== "object") return null;

  const fresh =
    typeof pending.at === "number" &&
    pending.at <= now &&
    now - pending.at <= PENDING_TTL_MS;
  if (fresh && pending.slug !== slug) return null;

  writeStore(PENDING_KEY, null);
  const answers = pending.answers;
  if (
    !fresh ||
    !answers ||
    typeof answers !== "object" ||
    Array.isArray(answers)
  )
    return null;
  return answers;
}

export function outbox() {
  const stored = readStore(OUTBOX_KEY, []);
  return Array.isArray(stored) ? stored : [];
}

export function queueResult(entry) {
  const kept = outbox().filter((other) => other.id !== entry.id);
  writeStore(OUTBOX_KEY, [...kept, entry].slice(-OUTBOX_LIMIT));
}

export function settleResult(id) {
  const kept = outbox().filter((entry) => entry.id !== id);
  writeStore(OUTBOX_KEY, kept.length ? kept : null);
}
