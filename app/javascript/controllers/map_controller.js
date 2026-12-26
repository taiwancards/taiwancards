import { Controller } from "@hotwired/stimulus";
import { escapeHtml } from "lib/html";
import { areaKey, openMap } from "lib/taiwan_map";
import {
  AREAS,
  areaAt,
  LABEL_LAYERS,
  labelText,
  ROAD_LAYERS,
  roadFilter,
} from "lib/taiwan_map_style";

const BOUNDS = [
  [112.5, 9.2],
  [126.5, 27.8],
];
const HOME = [119.9, 21.85, 122.1, 25.35];
const TYPING_PAUSE = 250;
const CLOSE_ZOOM = 15;
const REACH = 6;
const DENSE = new Set(["food", "shop"]);

const TRANSLATION_KEY = "map.translation";

export default class extends Controller {
  static targets = [
    "frame",
    "canvas",
    "poster",
    "input",
    "results",
    "group",
    "translation",
    "hint",
    "card",
    "failure",
  ];
  static values = { settings: Object, query: String, place: Object };

  connect() {
    this.active = true;
    this.found = [];
    this.translated = this.storedTranslation();
    this.paintTranslation();
    if (this.wanted) this.open();
  }

  get wanted() {
    return (
      this.placeValue.text ||
      this.queryValue ||
      window.location.hash.startsWith("#map=") ||
      window.matchMedia("(hover: hover)").matches
    );
  }

  open() {
    this.opened ||= this.draw();
    return this.opened;
  }

  async draw() {
    this.posterTarget.setAttribute("aria-busy", "true");
    try {
      const opened = await openMap(
        { ...this.settingsValue, translated: this.translated },
        {
          container: this.canvasTarget,
          bounds: HOME,
          fitBoundsOptions: { padding: 20 },
          maxBounds: BOUNDS,
          maxZoom: 19,
          maxPitch: 75,
          hash: "map",
          locale: this.wording,
        },
        () => this.active,
      );
      if (!opened) return false;
      this.maplibre = opened.maplibre;
      this.map = opened.map;
      return await this.start();
    } catch (error) {
      console.error(error);
      this.fail();
      return false;
    }
  }

  credit(event) {
    event.stopPropagation();
  }

  storedTranslation() {
    try {
      return localStorage.getItem(TRANSLATION_KEY) !== "off";
    } catch {
      return true;
    }
  }

  translate() {
    this.translated = !this.translated;
    try {
      localStorage.setItem(TRANSLATION_KEY, this.translated ? "on" : "off");
    } catch {}
    this.paintTranslation();
    this.map?.setLayoutProperty(
      "labels",
      "text-field",
      labelText({ ...this.settingsValue, translated: this.translated }),
    );
  }

  paintTranslation() {
    this.translationTarget.setAttribute(
      "aria-pressed",
      String(this.translated),
    );
  }

  disconnect() {
    this.active = false;
    clearTimeout(this.typing);
    this.searching?.abort();
    this.opening?.abort();
    this.map?.remove();
    this.map = null;
    this.opened = null;
    this.posterTarget.hidden = false;
    this.posterTarget.removeAttribute("aria-busy");
  }

  fail() {
    this.posterTarget.hidden = true;
    this.failureTarget.classList.replace("hidden", "grid");
  }

  start() {
    const {
      NavigationControl,
      GeolocateControl,
      FullscreenControl,
      ScaleControl,
      AttributionControl,
      Popup,
      Marker,
    } = this.maplibre;
    this.map.addControl(
      new AttributionControl({ compact: false }),
      "bottom-right",
    );
    this.map.addControl(
      new NavigationControl({ visualizePitch: true }),
      "bottom-right",
    );
    this.map.addControl(
      new GeolocateControl({
        positionOptions: { enableHighAccuracy: true },
        trackUserLocation: true,
      }),
      "bottom-right",
    );
    this.map.addControl(
      new FullscreenControl({ container: this.frameTarget }),
      "bottom-right",
    );
    this.map.addControl(new ScaleControl({ unit: "metric" }), "bottom-left");
    this.tooltip = new Popup({
      closeButton: false,
      closeOnClick: false,
      offset: 12,
      className: "taiwan-map-tooltip",
    });
    this.marker = new Marker({ color: "#d9480f" });
    this.map.on("click", (event) => this.pick(event));
    this.map.on("mousemove", (event) => this.hover(event));
    this.map.on("mouseout", () => this.leave());
    this.map.on("zoomend", () => this.explain());
    return new Promise((resolve) => {
      this.map.once("load", () => {
        this.element.dataset.ready = "true";
        this.posterTarget.hidden = true;
        resolve(true);
        if (this.placeValue.text) void this.show(this.placeValue);
        else if (this.queryValue) void this.openQuery();
      });
    });
  }

  get wording() {
    const { labels } = this.settingsValue;
    return {
      "NavigationControl.ZoomIn": labels.zoom_in,
      "NavigationControl.ZoomOut": labels.zoom_out,
      "NavigationControl.ResetBearing": labels.north,
      "GeolocateControl.FindMyLocation": labels.locate,
      "GeolocateControl.LocationNotAvailable": labels.unlocated,
      "FullscreenControl.Enter": labels.fullscreen,
      "FullscreenControl.Exit": labels.leave_fullscreen,
    };
  }

  near(point, layers) {
    const box = [
      [point.x - REACH, point.y - REACH],
      [point.x + REACH, point.y + REACH],
    ];
    return this.map.queryRenderedFeatures(box, { layers })[0];
  }

  areaUnder(point, layer) {
    return this.map.queryRenderedFeatures(point, {
      layers: [`${layer}-fill`],
    })[0];
  }

  located(point) {
    const village = this.areaUnder(point, "villages")?.properties;
    const town = this.areaUnder(point, "towns")?.properties;
    const county = this.areaUnder(point, "counties")?.properties;
    return {
      county: town?.c || village?.c || county?.n,
      township: town?.n || village?.t,
    };
  }

  describe(feature, point) {
    const props = feature.properties;
    if (feature.sourceLayer === "roads") {
      return { name: props.name, kind: "road", ...this.located(point) };
    }
    if (feature.sourceLayer === "counties") {
      return { name: props.n, kind: "county", county: props.n };
    }
    if (feature.sourceLayer === "towns") {
      return {
        name: props.n,
        kind: "township",
        county: props.c,
        township: props.n,
      };
    }
    if (feature.sourceLayer === "villages") {
      return {
        name: props.n,
        kind: "village",
        county: props.c,
        township: props.t,
      };
    }
    return {
      name: props.n,
      kind: props.k,
      county: props.c,
      township: props.t,
      elevation: props.e,
    };
  }

  target(point) {
    return (
      this.near(point, LABEL_LAYERS) ||
      this.near(point, ROAD_LAYERS) ||
      this.areaUnder(point, areaAt(this.map.getZoom()))
    );
  }

  pick({ point, lngLat }) {
    this.hideResults();
    const feature = this.target(point);
    if (!feature) return this.close();

    const subject = this.describe(feature, point);
    this.choose(subject, feature);
    if (feature.sourceLayer === "labels" || feature.sourceLayer === "detail") {
      this.point(feature.geometry.coordinates);
    } else {
      this.marker.remove();
    }
    if (feature.sourceLayer === "roads") this.point(lngLat);
    void this.describeCard(subject);
  }

  point(coordinates) {
    this.marker.setLngLat(coordinates).addTo(this.map);
  }

  hover({ point, lngLat }) {
    if (!window.matchMedia("(hover: hover)").matches) return;
    if (this.map.isMoving()) return;
    const feature = this.target(point);
    this.map.getCanvas().style.cursor = feature ? "pointer" : "";
    this.light(feature);
    if (!feature) {
      this.tooltip.remove();
      return;
    }
    const props = feature.properties;
    const lines = [
      ["name", props.n || props.name],
      ["zhuyin", props.z],
      ["pinyin", props.p],
    ].filter(([, text]) => text);
    this.tooltip
      .setLngLat(lngLat)
      .setHTML(
        lines
          .map(([css, text]) => `<p class="${css}">${escapeHtml(text)}</p>`)
          .join(""),
      )
      .addTo(this.map);
  }

  leave() {
    this.light(null);
    this.tooltip.remove();
  }

  light(feature) {
    const key = this.areaKey(feature);
    if (key?.id === this.lit?.id && key?.sourceLayer === this.lit?.sourceLayer)
      return;
    if (this.lit) this.map.setFeatureState(this.lit, { hovered: false });
    if (key) this.map.setFeatureState(key, { hovered: true });
    this.lit = key;
  }

  areaKey(feature) {
    if (!AREAS.some(({ layer }) => layer === feature?.sourceLayer)) return null;
    return {
      source: "places",
      sourceLayer: feature.sourceLayer,
      id: feature.id,
    };
  }

  choose(subject, feature) {
    this.forget();
    if (subject.kind === "road") {
      this.map.setFilter("road-chosen", roadFilter(subject.name));
      return;
    }
    const key = this.areaKey(feature) || areaKey(this.map, subject);
    if (!key) return;
    this.map.setFeatureState(key, { chosen: true });
    this.chosen = key;
  }

  forget() {
    if (this.chosen) this.map.setFeatureState(this.chosen, { chosen: false });
    this.chosen = null;
    this.map.setFilter("road-chosen", roadFilter(""));
  }

  async describeCard(subject) {
    this.opening?.abort();
    this.opening = new AbortController();
    const query = new URLSearchParams();
    Object.entries(subject).forEach(([key, value]) => {
      if (value !== undefined && value !== null) query.set(key, value);
    });
    try {
      const response = await fetch(`${this.settingsValue.card}?${query}`, {
        headers: { Accept: "text/html" },
        signal: this.opening.signal,
      });
      if (!response.ok) return;
      this.cardTarget.innerHTML = await response.text();
      this.cardTarget.classList.remove("hidden");
      this.cardTarget.scrollTop = 0;
    } catch (error) {
      if (error.name !== "AbortError") throw error;
    }
  }

  close() {
    this.opening?.abort();
    this.cardTarget.classList.add("hidden");
    this.marker.remove();
    this.forget();
  }

  async fly({ params: { box } }) {
    this.frameTarget.scrollIntoView({ block: "nearest" });
    if (await this.open())
      this.map.fitBounds(box, { padding: 30, maxZoom: 16 });
  }

  filter({ currentTarget }) {
    const pressed = currentTarget.getAttribute("aria-pressed") === "true";
    this.groupTargets.forEach((button) =>
      button.setAttribute(
        "aria-pressed",
        String(button === currentTarget && !pressed),
      ),
    );
    this.group = pressed ? null : currentTarget.dataset.group;
    void this.applyGroup();
  }

  async applyGroup() {
    if (!(await this.open())) return;
    LABEL_LAYERS.forEach((layer) => {
      const own = layer.startsWith("detail-")
        ? ["==", ["get", "m"], Number(layer.slice("detail-".length))]
        : null;
      const shown = this.group
        ? [
            "any",
            ["==", ["get", "g"], this.group],
            ["in", ["get", "k"], ["literal", ["county", "township"]]],
          ]
        : null;
      const rules = [own, shown].filter(Boolean);
      this.map.setFilter(layer, rules.length ? ["all", ...rules] : null);
    });
    this.explain();
  }

  explain() {
    const far = DENSE.has(this.group) && this.map.getZoom() < CLOSE_ZOOM;
    this.hintTarget.classList.toggle("hidden", !far);
  }

  type() {
    clearTimeout(this.typing);
    this.typing = setTimeout(() => this.search(), TYPING_PAUSE);
  }

  async search() {
    const query = this.inputTarget.value.trim();
    this.searching?.abort();
    if (!query) {
      this.hideResults();
      return [];
    }
    this.searching = new AbortController();
    try {
      const response = await fetch(
        `${this.settingsValue.search}?${new URLSearchParams({ q: query })}`,
        {
          headers: { Accept: "application/json" },
          signal: this.searching.signal,
        },
      );
      if (!response.ok) return [];
      this.found = await response.json();
      this.showResults();
      return this.found;
    } catch (error) {
      if (error.name !== "AbortError") throw error;
      return null;
    }
  }

  showResults() {
    this.resultsTarget.innerHTML = this.found.length
      ? this.found
          .map(
            (place, index) =>
              `<li><button type="button" class="block w-full px-4 py-2 text-left hover:bg-muted focus:bg-muted" data-action="map#select keydown->map#move" data-map-index-param="${index}">
                <span class="text-base font-semibold" lang="zh-TW">${escapeHtml(place.text)}</span>
                <span class="zhuyin text-xs" lang="zh-TW">${escapeHtml(place.zhuyin)}</span>
                <span class="pinyin text-xs">${escapeHtml(place.pinyin)}</span>
                <span class="block text-xs text-muted-foreground">${escapeHtml(place.line)}</span>
              </button></li>`,
          )
          .join("")
      : `<li class="px-4 py-3 text-sm text-muted-foreground">${escapeHtml(this.settingsValue.labels.nothing)}</li>`;
    this.resultsTarget.classList.remove("hidden");
  }

  hideResults() {
    this.resultsTarget.classList.add("hidden");
  }

  move(event) {
    if (event.key === "Escape") return this.hideResults();
    const step = { ArrowDown: 1, ArrowUp: -1 }[event.key];
    if (!step) return;
    event.preventDefault();
    const stops = [
      this.inputTarget,
      ...this.resultsTarget.querySelectorAll("button"),
    ];
    const next = stops.indexOf(document.activeElement) + step;
    stops[Math.max(0, Math.min(stops.length - 1, next))].focus();
  }

  async submit(event) {
    event.preventDefault();
    clearTimeout(this.typing);
    this.settle(await this.search());
  }

  async openQuery() {
    this.settle(await this.search());
  }

  settle(found) {
    if (!found?.length) return;
    const same = found.filter(({ text }) => text === found[0].text);
    if (same.length === 1) void this.show(same[0]);
  }

  select({ params: { index } }) {
    void this.show(this.found[index]);
  }

  async show(place) {
    this.hideResults();
    this.inputTarget.value = place.text;
    if (!(await this.open())) return;
    const subject = {
      name: place.text,
      kind: place.kind,
      county: place.county,
      township: place.township,
    };
    if (place.box) {
      this.marker.remove();
      this.map.fitBounds(place.box, { padding: 40 });
    } else {
      this.point([place.lng, place.lat]);
      this.map.flyTo({ center: [place.lng, place.lat], zoom: 15.5 });
    }
    this.map.once("idle", () => this.choose(subject));
    void this.describeCard(subject);
  }
}
