import { DOT, GROUP_COLORS, mapStyle } from "lib/taiwan_map_style";

const DOT_SIDE = 22;
const HAN_FONTS =
  '"PingFang TC", "Microsoft JhengHei", "Noto Sans TC", sans-serif';

let libraries = null;

async function load(worker) {
  const [maplibre, { Protocol }, basemaps] = await Promise.all([
    import("maplibre-gl"),
    import("pmtiles"),
    import("protomaps-basemaps"),
  ]);
  maplibre.setWorkerUrl(new URL(worker, window.location.href).href);
  maplibre.addProtocol("pmtiles", new Protocol().tile);
  return { maplibre, basemaps };
}

function addDots(map) {
  Object.entries(GROUP_COLORS).forEach(([group, color]) => {
    const canvas = document.createElement("canvas");
    canvas.width = DOT_SIDE;
    canvas.height = DOT_SIDE;
    const pen = canvas.getContext("2d");
    const middle = DOT_SIDE / 2;
    pen.arc(middle, middle, middle - 3, 0, Math.PI * 2);
    pen.fillStyle = color;
    pen.fill();
    pen.lineWidth = 3;
    pen.strokeStyle = "#ffffff";
    pen.stroke();
    map.addImage(`${DOT}${group}`, pen.getImageData(0, 0, DOT_SIDE, DOT_SIDE), {
      pixelRatio: 2,
    });
  });
}

export async function openMap(settings, options, wanted = () => true) {
  libraries ||= load(settings.worker).catch((error) => {
    libraries = null;
    throw error;
  });
  const { maplibre, basemaps } = await libraries;
  if (!wanted()) return null;
  const map = new maplibre.Map({
    style: mapStyle(settings, basemaps),
    attributionControl: false,
    localIdeographFontFamily: HAN_FONTS,
    ...options,
  });
  map.on("style.load", () => addDots(map));
  return { maplibre, map };
}

export function areaKey(map, { name, kind, county, township }) {
  const layer = { county: "counties", township: "towns", village: "villages" }[
    kind
  ];
  if (!layer) return null;
  const rules = [["==", ["get", "n"], name]];
  if (kind !== "county") rules.push(["==", ["get", "c"], county]);
  if (kind === "village") rules.push(["==", ["get", "t"], township]);
  const [feature] = map.querySourceFeatures("places", {
    sourceLayer: layer,
    filter: ["all", ...rules],
  });
  return feature && { source: "places", sourceLayer: layer, id: feature.id };
}
