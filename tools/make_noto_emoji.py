#!/usr/bin/env python3
"""writes app/fonts/NotoColorEmoji.ttf: Noto Color Emoji with smaller pictures, under the family name webcore asks for

usage: make_noto_emoji.py NotoColorEmoji.ttf app/fonts/NotoColorEmoji.ttf
source: github.com/googlefonts/noto-emoji, 2D/fonts/NotoColorEmoji.ttf, tag v2026-09-24-unicode18_0. needs fonttools and pillow
"""
import sys
from io import BytesIO

from fontTools.ttLib import TTFont
from PIL import Image

# an old phone draws emoji at 32 to 48 pixels, the full 109 only cost memory
PPEM = 48

font = TTFont(sys.argv[1])
strike, = font["CBLC"].strikes
pictures, = font["CBDT"].strikeData
scale = PPEM / strike.bitmapSizeTable.ppemY


def scaled(metrics, names):
    for name in names:
        if hasattr(metrics, name):
            setattr(metrics, name, round(getattr(metrics, name) * scale))


for picture in pictures.values():
    image = Image.open(BytesIO(picture.imageData)).convert("RGBA")
    width, height = round(image.width * scale), round(image.height * scale)
    # premultiplied, or the edges get dark
    image = image.convert("RGBa").resize((width, height), Image.LANCZOS).convert("RGBA")
    out = BytesIO()
    image.quantize(128, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE).save(out, "PNG", optimize=True)
    picture.imageData = out.getvalue()
    scaled(picture.metrics, ("BearingX", "BearingY", "Advance"))
    picture.metrics.width, picture.metrics.height = width, height

table = strike.bitmapSizeTable
table.ppemX = table.ppemY = PPEM
for line in (table.hori, table.vert):
    scaled(line, ("ascender", "descender", "widthMax", "minOriginSB", "minAdvanceSB", "maxBeforeBL", "minAfterBL"))
for sub in strike.indexSubTables:
    if hasattr(sub, "metrics"):
        sys.exit("shared metrics are not handled")

for record in font["name"].names:
    if record.nameID in (1, 4, 16):
        record.string = "Apple Color Emoji"
    elif record.nameID == 6:
        record.string = "NotoColorEmojiSmall"
font.save(sys.argv[2])
print(len(pictures), "pictures")
