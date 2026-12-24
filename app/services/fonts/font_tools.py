import json
import sys

from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont


def coverage(source):
    print(json.dumps(sorted(TTFont(source).getBestCmap())))


def rename(source, target, name):
    font = TTFont(source)
    postscript = name.replace(" ", "")
    style = "Bold" if font["OS/2"].usWeightClass >= 600 else "Regular"
    values = {
        1: name,
        2: style,
        3: f"{postscript}-{style}",
        4: f"{name} {style}",
        6: f"{postscript}-{style}",
        16: name,
        17: style,
        18: name,
        21: name,
        25: postscript,
    }
    for record in font["name"].names:
        if record.nameID in values:
            record.string = values[record.nameID]
    if "CFF " in font:
        cff = font["CFF "].cff
        cff.fontNames = [values[6]]
        top = cff.topDictIndex[0]
        top.FamilyName = name
        top.FullName = values[4]
        for index, part in enumerate(getattr(top, "FDArray", [])):
            part.FontName = f"{values[6]}-{index}"
    font.save(target)


def outline(source, fallback, target, rows):
    fonts = [TTFont(source), TTFont(fallback)]
    paths = []
    width = 0
    baseline = 0
    for row in rows:
        baseline += row["height"]
        cursor = 0
        for character in row["text"]:
            font = next(font for font in fonts if ord(character) in font.getBestCmap())
            glyphs = font.getGlyphSet()
            glyph = glyphs[font.getBestCmap()[ord(character)]]
            scale = row["size"] / font["head"].unitsPerEm
            pen = SVGPathPen(
                glyphs, ntos=lambda value: f"{value:.1f}".removesuffix(".0")
            )
            glyph.draw(TransformPen(pen, (scale, 0, 0, -scale, cursor, baseline)))
            if pen.getCommands():
                paths.append(pen.getCommands())
                bounds = BoundsPen(glyphs)
                glyph.draw(bounds)
                width = max(width, cursor + bounds.bounds[2] * scale)
            cursor += glyph.width * scale
    height = baseline + rows[-1]["size"] / 2
    with open(target, "w", encoding="utf-8") as file:
        file.write(
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width:.0f} {height:.0f}" '
            f'width="{width:.0f}" height="{height:.0f}">'
            f'<path fill="#0a0a0a" d="{"".join(paths)}"/></svg>\n'
        )


command, *arguments = sys.argv[1:]
if command == "coverage":
    coverage(*arguments)
elif command == "rename":
    rename(*arguments)
elif command == "outline":
    outline(*arguments[:3], json.loads(arguments[3]))
else:
    sys.exit(f"unknown command {command}")
