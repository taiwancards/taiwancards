import HanziLookup from "../../../vendor/javascript/hanzilookup.min.js";

const drawings = JSON.parse(await Bun.stdin.text());

const analyzed = drawings.map(([character, strokes]) => [
  character,
  new HanziLookup.AnalyzedCharacter(strokes).analyzedStrokes.map((stroke) =>
    stroke.subStrokes.map((sub) => [
      sub.direction,
      sub.length,
      sub.centerX,
      sub.centerY,
    ]),
  ),
]);

process.stdout.write(JSON.stringify(analyzed));
