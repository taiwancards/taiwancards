const FRAGMENTS = "tc-fragments";
const SHELLS = "tc-shells";
const ASSETS = "tc-assets";
const META = "tc-meta";
const FALLBACK = "tc-fallback";

const KEPT = new Set([FRAGMENTS, SHELLS, ASSETS, META, FALLBACK]);

const RELEASE = "§RELEASE§";

const TITLE_SLOT = "§TITLE§";
const MAIN_SLOT = "§MAIN§";
const CSS_SLOT = "§CSS§";
const JS_SLOT = "§JS§";

const LOCALES = ["en", "ru", "vi", "de", "id", "ja"];
const LANG = LOCALES.join("|");
const SHELL_KEY = "page";
const PATIENCE_MS = 4000;
const SILENCE_MS = 30000;

let silentUntil = 0;

const BROWSE_RULES = [
  [new RegExp(`^/(${LANG})/dict/?$`), () => "kind:word"],
  [new RegExp(`^/(${LANG})/characters/?$`), () => "kind:character"],
  [new RegExp(`^/(${LANG})/sentences/?$`), () => "kind:sentence"],
  [new RegExp(`^/(${LANG})/radicals/?$`), () => "kind:radical"],
  [new RegExp(`^/(${LANG})/liangci/?$`), () => "kind:measure_word"],
  [new RegExp(`^/(${LANG})/zhuci/?$`), () => "kind:particle"],
  [new RegExp(`^/(${LANG})/chengyu/?$`), () => "pack:chengyu"],
  [new RegExp(`^/(${LANG})/search/?$`), () => "kind:"],
  [
    new RegExp(`^/(${LANG})/tocfl/([A-Za-z0-9]+)$`),
    (match) => `pack:tocfl-${match[2].toLowerCase()}`,
  ],
];

const ROOT = new RegExp(`^/(?:${LANG})?$`);
const PREFIX = new RegExp(`^/(${LANG})(?=/|$)`);

const ASSET_PATHS = [
  /^\/assets\//,
  /^\/fonts\//,
  /^\/json\//,
  /^\/icon/,
  /^\/favicon/,
  /^\/apple-touch-icon/,
];

const NEVER = [
  /^\/auth\//,
  new RegExp(`^/(${LANG})/login(?:/code)?$`),
  /^\/up$/,
  /^\/changelog\//,
  /^\/research_(?:tw|cn)(?:\/|$)/,
  /^\/turnstile\//,
];

const PACKS = /\/packs\//;

self.addEventListener("install", (event) => {
  self.skipWaiting();
  event.waitUntil(keepFallbacks());
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((names) =>
        Promise.all(
          names
            .filter((name) => !KEPT.has(name))
            .map((name) => caches.delete(name)),
        ),
      )
      .then(() => self.clients.claim()),
  );
});

self.addEventListener("fetch", (event) => {
  const request = event.request;
  if (request.method !== "GET") return;

  const url = new URL(request.url);
  if (NEVER.some((rule) => rule.test(url.pathname))) return;

  if (isPage(request, url)) {
    event.respondWith(page(request, url));
    return;
  }

  if (isAsset(url)) event.respondWith(asset(request));
});

function isPage(request, url) {
  if (request.mode === "navigate") return true;
  if (url.origin !== self.location.origin) return false;

  return (request.headers.get("accept") || "").includes("text/html");
}

function isAsset(url) {
  if (PACKS.test(url.pathname)) return false;
  if (url.origin === self.location.origin)
    return ASSET_PATHS.some((rule) => rule.test(url.pathname));

  return /\.(woff2|ttf|otf|css|js|json)$/.test(url.pathname);
}

async function asset(request) {
  const cache = await caches.open(ASSETS);
  const hit = await cache.match(request);
  if (hit) return hit;

  const response = await fetch(request);
  if (response.ok || response.type === "opaque")
    cache.put(request, response.clone()).catch(() => {});

  return response;
}

async function page(request, url) {
  if (!navigator.onLine) {
    const stored = await stale(url);
    if (stored) return stored;
  }

  const live = fetch(request);

  try {
    return (await unlessSilent(live, request, url)) || (await live);
  } catch (error) {
    const stored = (await stale(url)) || (await fallback(url));
    if (stored) return stored;

    throw error;
  }
}

async function unlessSilent(live, request, url) {
  if (request.headers.has("Turbo-Frame")) return live;

  live.then(
    () => (silentUntil = 0),
    () => {},
  );

  const patience = Date.now() < silentUntil ? 0 : PATIENCE_MS;
  const silence = new Promise((resolve) => setTimeout(resolve, patience));
  const answer = await Promise.race([live, silence]);
  if (answer) return answer;

  if (patience > 0) silentUntil = Date.now() + SILENCE_MS;

  return copyOf(url).catch(() => null);
}

function fallbackPath(locale) {
  return `/${locale}/offline/fallback`;
}

async function keepFallbacks() {
  const cache = await caches.open(FALLBACK);

  await Promise.all(
    LOCALES.map(async (locale) => {
      try {
        const address = `${fallbackPath(locale)}?release=${encodeURIComponent(RELEASE)}`;
        const response = await fetch(address, {
          credentials: "omit",
          cache: "no-cache",
        });
        if (response.ok) await cache.put(fallbackPath(locale), response);
      } catch {}
    }),
  );
}

function spokenLocales() {
  return (self.navigator.languages || [])
    .map((tag) => tag.toLowerCase().split("-")[0])
    .map((code) => (code === "in" ? "id" : code))
    .filter((code) => LOCALES.includes(code));
}

async function fallback(url) {
  const cache = await caches.open(FALLBACK);
  const order = [
    localeOf(url.pathname),
    await storedLocale(),
    ...spokenLocales(),
    ...LOCALES,
  ].filter(Boolean);

  for (const locale of new Set(order)) {
    const hit = await cache.match(fallbackPath(locale));
    if (hit) return hit;
  }

  return null;
}

function localeOf(pathname) {
  const found = pathname.split("/")[1];

  return LOCALES.includes(found) ? found : null;
}

function relocate(pathname, locale) {
  const bare = pathname.replace(PREFIX, "");

  return `/${locale}${bare === "/" ? "" : bare}`;
}

async function storedLocale() {
  try {
    const cache = await caches.open(META);
    const hit = await cache.match("/__meta/packs");
    if (!hit) return null;

    const state = await hit.json();
    const pack = state.core || Object.values(state)[0];

    return pack && LOCALES.includes(pack.locale) ? pack.locale : null;
  } catch {
    return null;
  }
}

async function localesFor(pathname) {
  const asked = localeOf(pathname);
  const stored = await storedLocale();

  return [...new Set([asked, stored, ...LOCALES].filter(Boolean))];
}

function normalize(pathname) {
  return pathname.length > 1 ? pathname.replace(/\/+$/, "") : pathname;
}

async function fragmentFor(pathname) {
  const cache = await caches.open(FRAGMENTS);
  const hit = await cache.match(`/__frag${normalize(pathname)}`);

  return hit ? hit.json() : null;
}

async function copyOf(url) {
  const path = normalize(url.pathname);
  const locales = await localesFor(path);
  const entry = ROOT.test(path);

  for (const locale of locales) {
    const target = relocate(path, locale);
    const found = entry
      ? await fragmentFor(`/${locale}/offline/browse`)
      : await fragmentFor(target);
    if (found) return render(locale, found, "");

    const rule = BROWSE_RULES.find(([pattern]) => pattern.test(target));
    if (!rule) continue;

    const browse = await fragmentFor(`/${locale}/offline/browse`);
    if (browse) return render(locale, browse, rule[1](target.match(rule[0])));
  }

  return null;
}

async function stale(url) {
  const copy = await copyOf(url);
  if (copy) return copy;

  const path = normalize(url.pathname);
  const preset = ROOT.test(path) ? "" : "absent:1";

  for (const locale of await localesFor(path)) {
    const home = await fragmentFor(`/${locale}/offline`);
    if (home) return render(locale, home, preset);
  }

  return null;
}

async function shellFor(locale) {
  const cache = await caches.open(SHELLS);

  for (const language of [locale, ...LOCALES]) {
    const hit = await cache.match(`/__shell/${language}/${SHELL_KEY}`);
    if (hit) return hit.text();
  }

  return null;
}

async function assetTags() {
  const cache = await caches.open(META);
  const hit = await cache.match("/__meta/assets");

  return hit ? hit.json() : { css: "", js: "" };
}

async function render(locale, fragment, preset) {
  const shell = await shellFor(locale);
  if (!shell) return null;

  const tags = await assetTags();

  const html = shell
    .replace(CSS_SLOT, () => tags.css || "")
    .replace(JS_SLOT, () => tags.js || "")
    .replace(TITLE_SLOT, () => escapeText(fragment.t || ""))
    .replace(MAIN_SLOT, () => fragment.m || "")
    .replace(/<html\b/, () => `<html data-offline="${preset}"`);

  return new Response(html, {
    headers: {
      "content-type": "text/html; charset=utf-8",
      "cache-control": "no-store",
    },
  });
}

function escapeText(text) {
  return text.replace(
    /[&<>]/g,
    (character) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" })[character],
  );
}
