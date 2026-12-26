import { csrfToken } from "lib/csrf";
import { outbox, settleResult } from "lib/exam_paper";

const REJECTED = new Set([400, 404]);
const STALE_TOKEN = 422;

export const resultUrl = (exams, slug) =>
  `${String(exams).replace(/\/+$/, "")}/${encodeURIComponent(slug)}/result`;

async function freshToken() {
  const response = await fetch(window.location.href, {
    credentials: "same-origin",
    cache: "no-store",
    headers: { Accept: "text/html" },
  });
  if (!response.ok) return null;
  const page = new DOMParser().parseFromString(
    await response.text(),
    "text/html",
  );
  const token = page.querySelector('meta[name="csrf-token"]')?.content;
  if (!token) return null;
  const meta = document.querySelector('meta[name="csrf-token"]');
  if (meta) meta.content = token;
  return token;
}

function send(url, answers, token) {
  return fetch(url, {
    method: "POST",
    redirect: "manual",
    headers: {
      "Content-Type": "application/json",
      Accept: "application/json",
      "X-CSRF-Token": token,
    },
    body: JSON.stringify({ answers }),
    credentials: "same-origin",
  });
}

function accepted(response) {
  const json = (response.headers.get("Content-Type") || "").includes("json");
  return response.ok && json ? response.json() : null;
}

export async function postResult(url, answers) {
  try {
    let response = await send(url, answers, csrfToken());
    if (response.status === STALE_TOKEN) {
      const token = await freshToken().catch(() => null);
      if (token) response = await send(url, answers, token);
    }
    const payload = await accepted(response);
    if (payload) return { outcome: "saved", payload };
    if (REJECTED.has(response.status))
      return { outcome: "rejected", status: response.status };
    return { outcome: "failed", status: response.status };
  } catch {
    return { outcome: "failed", status: null };
  }
}

const running = new Map();

export function drainOutbox({ account, exams, onResult = () => {} }) {
  if (!account || !exams) return Promise.resolve(null);
  if (running.has(account)) return running.get(account);
  const work = (async () => {
    const summary = { saved: [], rejected: [], failed: [] };
    const tried = new Set();
    while (true) {
      const entry = outbox().find(
        (candidate) => candidate.owner === account && !tried.has(candidate.id),
      );
      if (!entry) break;
      tried.add(entry.id);
      const result = await postResult(
        resultUrl(exams, entry.slug),
        entry.answers,
      );
      if (result.outcome !== "failed") settleResult(entry.id);
      summary[result.outcome].push({ entry, ...result });
      onResult(entry, result);
      if (result.outcome === "failed") break;
    }
    summary.waiting = outbox().filter((entry) => entry.owner === account);
    return summary;
  })();
  running.set(account, work);
  void work.finally(() => running.delete(account));
  return work;
}
