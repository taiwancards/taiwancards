const HAN_FONT = ["Noto Sans Medium"];
const PLAIN_FONT = ["Noto Sans Regular"];
const COLORS = {
  nature: "#2f7d4f",
  culture: "#8a4fa3",
  transit: "#2563a8",
  food: "#c2571a",
  shop: "#b0861a",
  service: "#b33a4a",
  area: "#3f3f46",
};
const GROUND = {
  background: "#b5d9e8",
  water: "#b5d9e8",
  earth: "#f5f2ec",
  park_a: "#dcecd2",
  park_b: "#cfe6c4",
  wood_a: "#e0eed8",
  wood_b: "#d3e7c9",
  scrub_a: "#e4efdb",
  scrub_b: "#d9eacf",
  landcover: {
    grassland: "rgba(222, 236, 213, 1)",
    barren: "rgba(245, 240, 228, 1)",
    urban_area: "rgba(236, 233, 227, 1)",
    farmland: "rgba(233, 240, 222, 1)",
    glacier: "rgba(255, 255, 255, 1)",
    scrub: "rgba(228, 239, 219, 1)",
    forest: "rgba(214, 232, 205, 1)",
  },
};
const COUNTY_READING_ZOOM = 8.5;
const AREA_LINE = "#8b7f9e";
const HIGHLIGHT = "#d9480f";
const DETAIL_ZOOMS = [15, 16, 17];
const HIDDEN_SOURCES = new Set(["places", "pois", "boundaries", "earth"]);

export const DOT = "dot-";
export const GROUP_COLORS = COLORS;
export const LABEL_LAYERS = [
  "labels",
  ...DETAIL_ZOOMS.map((zoom) => `detail-${zoom}`),
];
export const ROAD_LAYERS = ["road-hit"];
export const AREAS = [
  { layer: "counties", from: 0, to: 8.5 },
  { layer: "towns", from: 8.5, to: 12.5 },
  { layer: "villages", from: 12.5, to: 24 },
];

const SECTIONS = [..."一二三四五六七八九"].map((digit) => `${digit}段`);

export function roadFilter(name) {
  const base = name.replace(/([路街道])[一二三四五六七八九十]+段$/, "$1");
  const names = name
    ? [base, ...SECTIONS.map((section) => `${base}${section}`)]
    : [];
  const spellings = names.flatMap((text) => [
    text,
    text.replaceAll("臺", "台"),
  ]);
  return ["in", ["get", "name"], ["literal", [...new Set(spellings)]]];
}

export function areaAt(zoom) {
  return AREAS.find(({ from, to }) => zoom >= from && zoom < to).layer;
}

function color() {
  const pairs = Object.entries(COLORS).flat();
  return ["match", ["get", "g"], ...pairs, COLORS.area];
}

const SMALL = { "font-scale": 0.78, "text-font": ["literal", PLAIN_FONT] };
const FAINT = { ...SMALL, "text-color": "#71717a" };

function parts(reading, names) {
  const lines = [["get", "n"], {}];
  if (reading) {
    lines.push(
      ["case", ["has", reading], ["concat", "\n", ["get", reading]], ""],
      SMALL,
    );
  }
  if (names.length) {
    lines.push(
      [
        "case",
        ["in", ["get", "k"], ["literal", ["county", "township"]]],
        ["match", ["get", "n"], ...names, ""],
        "",
      ],
      FAINT,
    );
  }
  return ["format", ...lines];
}

export function labelText({ reading, translated, names }) {
  const shown = translated
    ? Object.entries(names || {}).flatMap(([text, name]) => [text, `\n${name}`])
    : [];
  return [
    "step",
    ["zoom"],
    parts(null, shown),
    COUNTY_READING_ZOOM,
    parts(reading, shown),
  ];
}

function isArea() {
  return ["==", ["get", "g"], "area"];
}

function labelLayer(id, sourceLayer, minzoom, text, filter) {
  return {
    id,
    type: "symbol",
    source: "places",
    "source-layer": sourceLayer,
    minzoom,
    ...(filter ? { filter } : {}),
    layout: {
      "symbol-sort-key": ["get", "s"],
      "text-field": text,
      "text-font": HAN_FONT,
      "text-size": [
        "interpolate",
        ["linear"],
        ["zoom"],
        5,
        ["match", ["get", "k"], "county", 12, 11],
        10,
        ["match", ["get", "k"], "county", 18, "township", 14, 12],
        16,
        ["match", ["get", "k"], "township", 17, "settlement", 15, 13],
      ],
      "text-max-width": 14,
      "text-padding": 4,
      "text-variable-anchor-offset": [
        "case",
        isArea(),
        ["literal", ["center", [0, 0]]],
        [
          "literal",
          [
            "top",
            [0, 0.6],
            "left",
            [0.7, 0],
            "right",
            [-0.7, 0],
            "bottom",
            [0, -0.6],
          ],
        ],
      ],
      "text-justify": "auto",
      "icon-image": ["case", isArea(), "", ["concat", DOT, ["get", "g"]]],
      "icon-size": 1,
      "icon-padding": 1,
    },
    paint: {
      "text-color": color(),
      "text-halo-color": "#ffffff",
      "text-halo-width": 1.4,
    },
  };
}

function areaLayers({ layer, from, to }) {
  const lit = [
    "case",
    ["boolean", ["feature-state", "chosen"], false],
    0.22,
    ["boolean", ["feature-state", "hovered"], false],
    0.12,
    0,
  ];
  const chosen = ["boolean", ["feature-state", "chosen"], false];
  const widths = { counties: 1.4, towns: 0.8, villages: 0.6 };
  const visibleFrom = { counties: 4, towns: 8, villages: 12.5 };
  return [
    {
      id: `${layer}-fill`,
      type: "fill",
      source: "places",
      "source-layer": layer,
      minzoom: visibleFrom[layer],
      paint: { "fill-color": HIGHLIGHT, "fill-opacity": lit },
      metadata: { from, to },
    },
    {
      id: `${layer}-line`,
      type: "line",
      source: "places",
      "source-layer": layer,
      minzoom: visibleFrom[layer],
      paint: {
        "line-color": ["case", chosen, HIGHLIGHT, AREA_LINE],
        "line-width": ["case", chosen, 2.5, widths[layer]],
        "line-opacity": ["case", chosen, 1, 0.6],
        ...(layer === "villages" ? { "line-dasharray": [3, 2] } : {}),
      },
    },
  ];
}

function baseLayers({ layers, namedFlavor }) {
  return layers(
    "base",
    { ...namedFlavor("light"), ...GROUND },
    { lang: "zh-Hant" },
  )
    .filter((layer) => !HIDDEN_SOURCES.has(layer["source-layer"]))
    .map((layer) => {
      if (layer.type !== "symbol" || !layer.layout?.["text-field"])
        return layer;
      if (layer.id.includes("shields")) return layer;
      return {
        ...layer,
        layout: { ...layer.layout, "text-field": ["get", "name"] },
      };
    });
}

function land(source) {
  return {
    id: `${source}-land`,
    type: "fill",
    source,
    "source-layer": "earth",
    filter: ["==", ["geometry-type"], "Polygon"],
    paint: { "fill-color": GROUND.earth },
  };
}

export function mapStyle(settings, basemaps) {
  const { base, around, places, glyphs, sprite } = settings;
  const absolute = (path) => new URL(path, window.location.href).href;
  const template = (path) =>
    absolute(path).replace(/%7B/g, "{").replace(/%7D/g, "}");
  const ground = baseLayers(basemaps);
  const symbols = ground.findIndex((layer) => layer.type === "symbol");
  const roads = (paint, id, filter) => ({
    id,
    type: "line",
    source: "base",
    "source-layer": "roads",
    minzoom: 11,
    ...(filter ? { filter } : {}),
    layout: { "line-cap": "round", "line-join": "round" },
    paint,
  });
  return {
    version: 8,
    glyphs: template(glyphs),
    sprite: absolute(sprite),
    sources: {
      base: {
        type: "vector",
        url: `pmtiles://${absolute(base)}`,
        attribution:
          '<a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noopener">© OpenStreetMap</a>',
      },
      around: { type: "vector", url: `pmtiles://${absolute(around)}` },
      places: {
        type: "vector",
        url: `pmtiles://${absolute(places)}`,
        promoteId: "id",
      },
    },
    layers: [
      ground[0],
      land("around"),
      land("base"),
      ...ground.slice(1, symbols),
      ...AREAS.flatMap(areaLayers),
      roads(
        { "line-color": "#000000", "line-width": 14, "line-opacity": 0 },
        "road-hit",
        ["has", "name"],
      ),
      roads(
        { "line-color": HIGHLIGHT, "line-width": 6, "line-opacity": 0.65 },
        "road-chosen",
        roadFilter(""),
      ),
      ...ground.slice(symbols),
      ...DETAIL_ZOOMS.toReversed().map((zoom) =>
        labelLayer(
          `detail-${zoom}`,
          "detail",
          zoom,
          ["get", "n"],
          ["==", ["get", "m"], zoom],
        ),
      ),
      labelLayer("labels", "labels", 4, labelText(settings), null),
    ],
  };
}
