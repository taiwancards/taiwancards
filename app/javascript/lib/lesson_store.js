const RETURN_KEY = "course-lesson-return";
const PRISTINE = new WeakMap();

export function keepPristine(element) {
  if (!PRISTINE.has(element)) PRISTINE.set(element, element.cloneNode(true));
}

export function pristineCopy(element) {
  return (PRISTINE.get(element) || element).cloneNode(true);
}

export function storeRoot(element) {
  return element.closest("[data-lesson-store]");
}

function parsed(text) {
  try {
    const value = JSON.parse(text || "{}");
    return value && typeof value === "object" ? value : {};
  } catch {
    return {};
  }
}

export function readStore(key) {
  if (!key) return {};
  try {
    return parsed(window.localStorage.getItem(key));
  } catch {
    return {};
  }
}

export function writeStore(key, data) {
  try {
    window.localStorage.setItem(key, JSON.stringify(data));
  } catch {
    return;
  }
}

export function mergedAnswers(server, local) {
  const answers = {};
  [server, local].forEach((source) => {
    Object.entries(source || {}).forEach(([id, value]) => {
      if (typeof value === "boolean" && !(id in answers)) answers[id] = value;
    });
  });
  return answers;
}

export function lessonAnswers(root) {
  if (!root) return {};
  return mergedAnswers(
    parsed(root.dataset.lessonAnswers),
    readStore(root.dataset.lessonStore).tasks,
  );
}

export function storedVerdict(element) {
  const root = storeRoot(element);
  const id = element.dataset.taskId;
  if (!root || !id) return undefined;
  return lessonAnswers(root)[id];
}

export function rememberTask(element, correct) {
  const root = storeRoot(element);
  const id = element.dataset.taskId;
  if (!root || !id) return;
  const key = root.dataset.lessonStore;
  const data = readStore(key);
  const tasks = data.tasks || {};
  if (id in tasks) return;
  writeStore(key, { ...data, tasks: { ...tasks, [id]: correct } });
}

export function rememberTab(key, tab) {
  if (!key || !tab) return;
  writeStore(key, { ...readStore(key), tab });
}

export function forgetStore(key) {
  try {
    window.localStorage.removeItem(key);
  } catch {
    return;
  }
}

export function starterPlace(data, steps) {
  const { index, results } = data;
  if (data.steps !== steps || !Number.isInteger(index)) return null;
  if (index < 0 || index >= steps) return null;
  return {
    index,
    results: {
      symbols: mergedAnswers(results?.symbols),
      words: mergedAnswers(results?.words),
    },
  };
}

export function storedTally(answers, ids) {
  let correct = 0;
  let answered = 0;
  new Set(ids).forEach((id) => {
    if (!Object.prototype.hasOwnProperty.call(answers, id)) return;
    answered += 1;
    if (answers[id] === true) correct += 1;
  });
  return { correct, answered };
}

export function safeReturn(entry) {
  if (!entry || typeof entry.href !== "string") return null;
  if (!entry.href.startsWith("/") || entry.href.startsWith("//")) return null;
  return { href: entry.href, label: String(entry.label || "") };
}

export function readReturn() {
  try {
    return safeReturn(parsed(window.sessionStorage.getItem(RETURN_KEY)));
  } catch {
    return null;
  }
}

export function rememberReturn(entry) {
  try {
    window.sessionStorage.setItem(RETURN_KEY, JSON.stringify(entry));
  } catch {
    return;
  }
}

export function forgetReturn() {
  try {
    window.sessionStorage.removeItem(RETURN_KEY);
  } catch {
    return;
  }
}
