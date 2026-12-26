"""Pack TH08 menu sprites from the standalone UI export into tiled 3DS atlases."""
import base64
import io
import json
import sys
import zlib
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps

source, output, labels, cursor_dir, gothic, english, ring, spell_hud = map(Path, sys.argv[1:])
data = json.JSONDecoder().raw_decode(source.read_text("utf8").split("const D=", 1)[1])[0]
tiles = {}


def image(key):
    payload = data["img"][key].split(",", 1)[1]
    return Image.open(io.BytesIO(base64.b64decode(payload))).convert("RGBA")


def add(key, tile, size=None):
    if size:
        tile = tile.resize(size, Image.Resampling.LANCZOS)
    tiles[key] = tile


for key in data["img"]:
    if key.startswith("pick_"):
        size = (182, 182) if key.startswith("pick_team") and key[-1].isdigit() and "Name" not in key else None
        add(key, image(key), size)
# TH07 Display::DrawCursor uses the TH06 ASCII arrow at 75% scale.
box = (240, 112, 256, 128)
cursor = Image.open(cursor_dir / "ascii.png").convert("RGB").crop(box)
cursor.putalpha(Image.open(cursor_dir / "ascii_a.png").convert("L").crop(box))
for i in range(4):
    add(f"arrow{i}", cursor.rotate(90 * i))

# Separate the PC glyphs before filtering. Adjacent cells share outline pixels.
ascii_sheet = image("a0")
for code in range(33, 127):
    x, y = code % 16 * 16, code // 16 * 16
    glyph = ascii_sheet.crop((x, y, x + 16, y + 16))
    ink = glyph.convert("L").point(lambda v: 255 if v >= 48 else 0)
    ink = Image.fromarray(np.minimum(np.asarray(ink), np.asarray(glyph.getchannel("A"))))
    edge = ink.filter(ImageFilter.MaxFilter(5))
    alpha = np.minimum(np.asarray(glyph.getchannel("A")), np.asarray(edge))
    glyph.putalpha(Image.fromarray(alpha))
    left, _, right, _ = ink.getbbox() or (0, 0, 16, 16)
    add(f"glyph{code-33}", glyph.crop((max(0, left-2), 0, min(16, right+2), 16)))

# TH08 TextRaster::render uses a doubled MS Gothic face, weight 600,
# four two-pixel outline offsets and a five-bit vertical color ramp.
def pc_text(text, size, limit, color=0xffffff):
    font = ImageFont.truetype(str(gothic), size * 2 - 2, index=0)
    width = int(np.ceil(font.getlength(text))) + 8
    mask = Image.new("L", (width, size * 2 + 6))
    pen = ImageDraw.Draw(mask)
    pen.text((3, 2), text, font=font, fill=255, stroke_width=1, anchor="lt")
    outline = Image.new("L", mask.size)
    for dx, dy in ((-2, 0), (2, 0), (0, -2), (0, 2)):
        outline.paste(255, (dx, dy, dx + mask.width, dy + mask.height), mask)
    ink = Image.new("RGBA", mask.size)
    ink.putalpha(outline)
    red, green, blue = [(color >> shift) & 31 for shift in (3, 11, 19)]
    for y in range(mask.height):
        falloff = y / mask.height * (2 / 3 if red >= blue else .5)
        channels = (red - int(red * falloff) if red >= blue else red,
                    green - int(green * falloff),
                    blue if red >= blue else blue - int(blue * falloff))
        line = tuple((v << 3) | (v >> 2) for v in channels)
        box = (0, y, width, y + 1)
        ink.paste(line + (255,), box, mask.crop(box))
    return ink.resize((min(limit, width // 2), size + 3), Image.Resampling.BILINEAR)


def patch(name):
    return json.loads((english / name).read_text("utf-8-sig"))


spells = patch("th08/spells.js")
themes = patch("themes.js")
comments = patch("th08/musiccmt.js")
for i, japanese in enumerate(data["spells"]):
    for prefix, name in (("spell", japanese), ("enSpell", spells[str(i)])):
        add(f"{prefix}{i}", pc_text(name, 15, 296))
        add(f"{prefix}Row{i}", pc_text(name, 13, 165))

for key in ("t2", "h0", "replayEn", "resultLogo"):
    add(key, image(key))
# TH06 gameplay_material uses alternating mirrored 160x16 strips.
# Store one complete vertical period of the 400x480 surface in the HUD atlas.
material = tiles["h0"].crop((0, 240, 160, 256))
material.putalpha(255)
strip = Image.new("RGBA", (512, 32))
for x in range(0, 400, 160):
    tile = ImageOps.mirror(material) if x // 160 % 2 else material
    strip.paste(tile, (x, 0))
    strip.paste(ImageOps.flip(tile), (x, 16))


for index in range(8):
    add(f"portrait{index}", image(f"t{[3,4,6,5,7,8,9,10][index]}"), (164,164))
    for jp in range(2):
        group, side = divmod(index,2)
        original = image(f"t{11+group}" if jp else f"pick_team{group}")
        width = (94 if jp else 118) if index == 6 else (80 if jp else 96)
        top = (134 if side else 54) + jp
        add(f"side{index+jp*8}", original.crop((0,top,width,top+19)))
    add(f"person{index}", image(f"t{index+3}").crop((0, 0, 512, 480)), (216, 202))
    if index < 4:
        add(f"jpTeam{index}", image(f"t{11+index}"), (182, 182))
    add(f"jpSolo{index}", image(f"t{15+index}").crop((0, 36, 256, 68)))
for key in ("title", "selection", "music", "records"):
    add(key, image(key), (400, 240))
sheet, x, y, width, height = data["rect"]["t0"]
add("titleLogo", image(sheet).crop((x, y, x + width, y + height)),
    (width // 2, height // 2))
add("musicLogo", image("m0").crop((0, 0, 256, 64)))
for key, url in json.loads(labels.read_text("utf8")).items():
    tile = Image.open(io.BytesIO(base64.b64decode(url.split(",", 1)[1]))).convert("RGBA")
    add(key, tile, (tile.width // 2, tile.height // 2))

def music_lines(lines, japanese):
    font = ImageFont.truetype(str(gothic), 24, index=0)
    result = []
    separator = "" if japanese else " "
    body = separator.join(line.strip() for line in lines[2:])
    for line in (lines[1].strip(), body):
        while font.getlength(line) > 584:
            end = 1
            while end < len(line) and font.getlength(line[:end + 1]) <= 584:
                end += 1
            space = line.rfind(" ", 1, end + 1)
            if space > 0:
                end = space
            result.append(line[:end])
            line = line[end:].lstrip()
        result.append(line)
    return result


for i, (title, notes, *_) in enumerate(data["songs"]):
    for prefix, name, lines in (("song", title, notes),
                                ("enSong", themes[f"th08_{i+1:02d}"], comments[str(i+1)])):
        add(f"{prefix}{i}", pc_text(name, 13, 352, 0xc0e0ff))
        wrapped = music_lines(lines, prefix == "song")
        if len(wrapped) > 10:
            raise ValueError(f"Music Room comment exceeds ten lines: {name}")
        for j in range(10):
            line = wrapped[j] if j < len(wrapped) else ""
            add(f"{prefix}Note{i*10+j}", pc_text(line, 13, 296, 0xffe0c0))
for key, (sheet, x, y, w, h) in data["rect"].items():
    if key == "r40":
        add("finalStats", image(sheet).crop((0, 0, 256, 204)))
    if key.startswith("r") and key[1:].isdigit() and 33 <= int(key[1:]) <= 39:
        for prefix, atlas in (("saveJa", sheet), ("saveUs", "saveEn")):
            add(prefix+str(int(key[1:])-33), image(atlas).crop((x,y,x+w,y+h)))
    if key == "r37":
        add("resultJa", image(sheet).crop((x,y,x+w,y+h)))
    if key in ("t152", "t153", "t154", "t155"):
        add("promptJa"+str(int(key[1:])-152), image(sheet).crop((x,y,x+w,y+h)))
    if key.startswith("a") and key[1:].isdigit() and 268 <= int(key[1:]) <= 276:
        for prefix, atlas in (("pauseJa", sheet), ("pauseUs", "pauseEn")):
            add(prefix+str(int(key[1:])-268), image(atlas).crop((x,y,x+w,y+h)))
    if key in ("t15", "t19", "t23", "t29", "t33", "t65", "t67", "t77", "t79", "t81", "t83", "t89"):
        add("option"+key[1:], image(sheet).crop((x,y,x+w,y+h)))

# Keep each allocation small enough for fragmented linear memory. Pack the
# two languages together so changing language does not require a second atlas.
page_size = 512
selection = ("selection", "pick_", "column", "side", "person", "portrait",
             "jpTeam", "jpSolo", "promptJa", "arrow", "glyph")
pages = []
positions = {}
shelves = []
for key, tile in sorted(tiles.items(), key=lambda item: (not item[0].startswith(("glyph", "h0", "arrow")),
                                                         not item[0].startswith(selection),
                                                         -item[1].height, -item[1].width)):
    if tile.width + 2 > page_size or tile.height + 2 > page_size:
        raise ValueError(key)
    for shelf in shelves:
        if tile.height <= shelf[3] and shelf[1] + tile.width < page_size:
            break
    else:
        y = shelves[-1][2] + shelves[-1][3] + 2 if shelves else 1
        if not pages or y + tile.height >= page_size:
            pages.append(Image.new("RGBA", (page_size, page_size)))
            y = 1
        shelf = [len(pages) - 1, 1, y, tile.height]
        shelves.append(shelf)
    page, x, y, height = shelf
    pages[page].paste(tile, (x, y))
    positions[key] = (page, x, y, *tile.size)
    shelf[1] += tile.width + 2

with output.open("w", encoding="ascii") as out:
    print("namespace UiArt { struct Tile { int page,x,y,w,h; };", file=out)
    print(f"constexpr unsigned pageSize = {page_size};", file=out)
    required = sorted({tile[0] for key, tile in positions.items() if key.startswith(selection)})
    print("constexpr unsigned selectionPages[]{" + ",".join(map(str, required)) + "};", file=out)
    for key, values in sorted(positions.items()):
        print("constexpr Tile %s{%s};" % (key, ",".join(map(str,values))), file=out)
    for prefix,count in (("portrait",8),("side",16),("saveJa",7),("saveUs",7),("arrow",4),("glyph",94),("spellRow",222),("pauseJa",9),("pauseUs",9),("promptJa",4),("song",21),("songNote",210),("enSong",21),("enSongNote",210),("enSpell",222),("enSpellRow",222),("column",8),("spell",222),("replayJa",5),("person",8),("jpTeam",4),("jpSolo",8),("pick_team",4),("pick_solo",8),
                         ("pick_teamName",4),("pick_jpTeamName",4),("pick_prompt",4),
                         ("pick_card",10),("pick_title",10),("pick_desc",10),
                         ("pick_modeTitle",4),("pick_modeDesc",4),("pick_modeCard",4),("pick_note",4)):
        print("constexpr Tile %sList[]{%s};" % (prefix, ",".join(prefix+str(i) for i in range(count))),file=out)
    print("constexpr int spellLevel[]{" + ",".join(map(str,data["diff"])) + "};", file=out)
    print("struct Page {const unsigned char *data; unsigned size;};",file=out)
    import struct
    raw = ring.read_bytes()
    if struct.unpack_from("<7I", raw) != (0x324e5854, 32, 32, 32, 32, 0, 0) or len(raw) != 4124:
        raise ValueError("Expected TH06 32x32 RGBA8 boss-lifebar.bin")
    print("constexpr unsigned char bossRing[]{" + ",".join(map(str, raw[28:])) + "};", file=out)
    hud = spell_hud.read_bytes()
    if len(hud) != 512 * 64 * 4:
        raise ValueError("Expected TH07 512x64 RGBA8 spell-hud.bin")
    print("constexpr unsigned char spellHud[]{", file=out)
    for start in range(0, len(hud), 64):
        print(",".join(map(str, hud[start:start+64])) + ",", file=out)
    print("};", file=out)
    # RGBA4 collapses the dark material into a flat color with isolated dots.
    abgr = np.asarray(strip)[:, :, ::-1]
    tiled = abgr.reshape(4, 2, 2, 2, 64, 2, 2, 2, 4).transpose(0, 4, 1, 5, 2, 6, 3, 7, 8)
    material_bytes = tiled.tobytes()
    print("constexpr unsigned char hudMaterial[]{", file=out)
    for start in range(0, len(material_bytes), 64):
        print(",".join(map(str, material_bytes[start:start+64])) + ",", file=out)
    print("};", file=out)
    for index, page in enumerate(pages):
        rgba = np.asarray(page,dtype=np.uint16) >> 4
        packed = sum(rgba[:,:,i] << (12-4*i) for i in range(4))
        tiled = packed.reshape(page_size//8,2,2,2,page_size//8,2,2,2).transpose(0,4,1,5,2,6,3,7)
        compressed = zlib.compress(tiled.astype("<u2",copy=False).tobytes(), 9)
        print("constexpr unsigned char page%d[]={" % index,file=out)
        for start in range(0,len(compressed),64):
            print(",".join(map(str,compressed[start:start+64]))+",",file=out)
        print("};",file=out)
    print("constexpr Page pixels[]={",file=out)
    for index in range(len(pages)):
        print("{page%d,sizeof(page%d)}," % (index,index),file=out)
    print("}; }",file=out)
