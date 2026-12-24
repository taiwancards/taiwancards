const NS = "http://www.w3.org/2000/svg";
const SIZE = 1024;
const BASELINE = 900;
const MARGIN = 24;

function node(name, attributes) {
  const element = document.createElementNS(NS, name);
  Object.entries(attributes).forEach(([key, value]) =>
    element.setAttribute(key, value),
  );
  return element;
}

function emptyPlace(medians) {
  const points = medians.flat();
  const xs = points.map(([x]) => x);
  const ys = points.map(([, y]) => BASELINE - y);
  const left = Math.max(Math.min(...xs) - MARGIN, 8);
  const top = Math.max(Math.min(...ys) - MARGIN, 8);
  const right = Math.min(Math.max(...xs) + MARGIN, SIZE - 8);
  const bottom = Math.min(Math.max(...ys) + MARGIN, SIZE - 8);

  return node("rect", {
    x: left,
    y: top,
    width: right - left,
    height: bottom - top,
    rx: 40,
    fill: "none",
    stroke: "var(--brand)",
    "stroke-width": 10,
    "stroke-dasharray": "36 28",
  });
}

function strokes(outlines, fill) {
  const group = node("g", {
    transform: `scale(1,-1) translate(0,-${BASELINE})`,
    fill,
  });
  outlines.forEach((d) => group.append(node("path", { d })));
  return group;
}

export function drawCharacter(target, data, picked, whole) {
  const chosen = new Set(picked);
  const inPart = (_, index) => chosen.has(index);
  const outside = (_, index) => !chosen.has(index);
  const svg = node("svg", {
    viewBox: `0 0 ${SIZE} ${SIZE}`,
    class: "h-full w-full",
    "aria-hidden": "true",
  });

  svg.append(strokes(data.strokes.filter(outside), "currentColor"));
  svg.append(
    whole
      ? strokes(data.strokes.filter(inPart), "var(--brand)")
      : emptyPlace(data.medians.filter(inPart)),
  );
  target.replaceChildren(svg);
}
