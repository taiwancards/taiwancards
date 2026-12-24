const NS = "http://www.w3.org/2000/svg";

const bare = (family) => family.replace(/^["']|["']$/g, "");

export function fontReady(family) {
  return [...document.fonts].some(
    (face) => bare(face.family) === family && face.status === "loaded",
  );
}

export function drawGlyph(target, character, family) {
  const svg = document.createElementNS(NS, "svg");
  svg.setAttribute("viewBox", "0 0 1024 1024");
  svg.setAttribute("class", "h-full w-full overflow-visible");
  const text = document.createElementNS(NS, "text");
  text.setAttribute("x", 512);
  text.setAttribute("y", 900);
  text.setAttribute("text-anchor", "middle");
  text.setAttribute("font-size", 1024);
  text.setAttribute("fill", "currentColor");
  text.style.fontFamily = `"${family}"`;
  text.textContent = character;
  svg.append(text);
  target.replaceChildren(svg);
}
