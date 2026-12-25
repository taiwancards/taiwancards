const SVG = "http://www.w3.org/2000/svg";
const EDGE = 960;
const MARK_GAP = 140;

function node(name, attributes) {
  const element = document.createElementNS(SVG, name);
  Object.entries(attributes).forEach(([key, value]) =>
    element.setAttribute(key, value),
  );
  return element;
}

function points(path) {
  const numbers = path.match(/-?\d+(\.\d+)?/g).map(Number);
  const pairs = [];
  for (let at = 0; at + 1 < numbers.length; at += 2)
    pairs.push([within(numbers[at]), within(900 - numbers[at + 1])]);
  return pairs;
}

function within(value) {
  return Math.min(EDGE, Math.max(1024 - EDGE, value));
}

function markPlace(paths, taken) {
  const gap = ([x, y]) =>
    Math.min(...taken.map(([a, b]) => Math.hypot(a - x, b - y)));
  const spots = paths.flatMap(points);
  return (
    spots.find((spot) => gap(spot) >= MARK_GAP) ||
    spots.reduce((best, spot) => (gap(spot) > gap(best) ? spot : best))
  );
}

export function drawGlyph(strokes, groups = [], { rest = "plain" } = {}) {
  const svg = node("svg", {
    viewBox: "0 0 1024 1024",
    class: "cj-glyph",
    "aria-hidden": "true",
  });
  const body = node("g", { transform: "scale(1,-1) translate(0,-900)" });
  const marks = node("g", {});
  const taken = [];
  const owner = new Map(
    groups.flatMap((group) => group.strokes.map((stroke) => [stroke, group])),
  );

  strokes.forEach((path, index) => {
    const group = owner.get(index + 1);
    body.append(
      node("path", {
        d: path,
        class: group ? `cj-part cj-tone-${group.tone}` : `cj-rest-${rest}`,
      }),
    );
  });

  groups
    .filter((group) => group.mark && strokes[group.strokes[0] - 1])
    .forEach((group) => {
      const [x, y] = markPlace(
        group.strokes.map((stroke) => strokes[stroke - 1]).filter(Boolean),
        taken,
      );
      taken.push([x, y]);
      const label = node("text", { x, y, class: "cj-mark-text" });
      label.textContent = group.mark;
      marks.append(
        node("circle", {
          cx: x,
          cy: y,
          r: 62,
          class: `cj-mark cj-tone-${group.tone}`,
        }),
        label,
      );
    });

  svg.append(body, marks);
  return svg;
}

export function litGroups(entry, count) {
  return (entry.parts || []).slice(0, count).map((part, index) => ({
    strokes: part.strokes,
    tone: index + 1,
    mark: index + 1,
  }));
}

export function cutGroups(entry) {
  const parts = entry.parts || [];
  const side = (role) =>
    parts.filter((part) => part.role === role).flatMap((part) => part.strokes);
  const head = side("head");
  const body = [...side("body"), ...(entry.dropped || [])];

  if (!head.length)
    return [
      { strokes: parts.flatMap((part) => part.strokes), tone: 1, mark: "" },
    ];
  return [
    { strokes: head, tone: 1, mark: 1 },
    { strokes: body, tone: 2, mark: 2 },
  ];
}
