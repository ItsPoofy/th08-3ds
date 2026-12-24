"""Bake a compact tiled alpha atlas for the lower screen."""
from pathlib import Path
import sys
import json
from PIL import Image, ImageFont, ImageDraw

path = Path(sys.argv[2])
font = ImageFont.truetype(str(path), 63) if path.exists() else ImageFont.load_default(size=63)
labels = dict(line.split("|", 1) for line in Path(__file__).with_name("menu_ja.txt")
              .read_text(encoding="utf-8-sig").splitlines() if line)
chars = "".join(map(chr, range(32, 127))) + "".join(sorted(set("".join(labels.values()))))
if len(chars) > 512:
    raise ValueError("Too many menu glyphs")
atlas = Image.new("L", (1024, 512))
widths = []
for index, char in enumerate(chars):
    tile = Image.new("L", (96, 96))
    ImageDraw.Draw(tile).text((3, 72), char, fill=255, font=font, anchor="ls")
    atlas.paste(tile.resize((32, 32), Image.Resampling.LANCZOS),
                (index % 32 * 32, index // 32 * 32))
    widths.append(round(font.getlength(char) / 3, 2))

data = bytearray()
for y in range(0, 512, 8):
    for x in range(0, 1024, 8):
        for i in range(64):
            dx = (i & 1) + ((i >> 1) & 2) + ((i >> 2) & 4)
            dy = ((i >> 1) & 1) + ((i >> 2) & 2) + ((i >> 3) & 4)
            data.append(atlas.getpixel((x + dx, y + dy)))
data = bytes((a >> 4) | (b & 240) for a, b in zip(data[::2], data[1::2]))
with Path(sys.argv[1]).open("w") as output:
    output.write("constexpr struct {const char *text; const char16_t *glyphs;} labels[] = {\n")
    for key, translation in sorted(labels.items()):
        codes = "".join("\\x%04x" % chars.index(ch) for ch in translation) + "\\xffff"
        output.write('{' + json.dumps(key) + ',u"' + codes + '"},\n')
    output.write("};\n")
    output.write("constexpr float widths[] = {" + ",".join(map(str, widths)) + "};\n")
    output.write("constexpr unsigned char pixels[] = {\n")
    for i in range(0, len(data), 64):
        output.write(",".join(map(str, data[i:i+64])) + ",\n")
    output.write("};\n")
