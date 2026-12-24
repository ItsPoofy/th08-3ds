"""Retain TH08 title01 lettering and give each button a full RGBA8 halo."""
import base64
import io
import json
from pathlib import Path
import sys
import zlib

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

PADDING = 12
SCALE = 3
ORIGINAL = {
    "Start": 1, "Extra Start": 3, "Practice Start": 5, "Replay": 7,
    "Result": 9, "Music Room": 11, "Option": 15, "Player": 19,
    "BGM": 23, "SlowMode": 29, "Key Config": 33, "On": 65, "Off": 67,
    "Shot": 77, "Bomb": 79, "Slow": 81, "Skip": 83, "Pause": 89,
}


def compose(ink, scale):
    # Fitted to the interior of the original Replay glow, excluding its cut edges.
    alpha = ink.getchannel("A").filter(ImageFilter.GaussianBlur(3.5 * scale))
    halo = Image.new("RGBA", ink.size, "#ffbbee")
    halo.putalpha(alpha.point(lambda v: min(255, round(v * 1.36))))
    halo.alpha_composite(ink)
    if scale > 1:
        halo = halo.resize((ink.width // scale, ink.height // scale), Image.Resampling.LANCZOS)
    return halo


def restore(sprite):
    # title01 uses neutral ink and a pink glow. At the outer black contour
    # red is entirely from the glow, so subtract its premultiplied coverage.
    r, g, b, a = np.moveaxis(np.asarray(sprite, dtype=float), 2, 0)
    neutral = (r == g) & (g == b)
    coverage = np.where(neutral, a, a * (1 - r / 255))
    face = np.where(neutral, r, 0)
    rgba = np.stack((face, face, face, np.rint(coverage)), axis=-1).astype("uint8")
    ink = Image.new("RGBA", (sprite.width + 2 * PADDING, sprite.height + 2 * PADDING))
    ink.paste(Image.fromarray(rgba), (PADDING, PADDING))
    return compose(ink, 1)


def render(text, font):
    # One supersampled silhouette for the entire label, including letter gaps.
    box = font.getbbox(text)
    width = (box[2] - box[0] + SCALE - 1) // SCALE + 16
    ink = Image.new("RGBA", ((width + 2 * PADDING) * SCALE, 56 * SCALE))
    origin = ((PADDING + 8) * SCALE - box[0],
              (PADDING + 16) * SCALE - (box[1] + box[3]) // 2)
    ImageDraw.Draw(ink).text(origin, text, font=font, fill="white",
                             stroke_width=2 * SCALE + 1, stroke_fill="black")
    ImageDraw.Draw(ink).text(origin, text, font=font, fill="white",
                             stroke_width=1, stroke_fill="white")
    return compose(ink, SCALE)


def originals(source):
    data = json.JSONDecoder().raw_decode(source.read_text("utf8").split("const D=", 1)[1])[0]
    sheet = Image.open(io.BytesIO(base64.b64decode(data["img"]["t1"].split(",")[1]))).convert("RGBA")
    for name, index in ORIGINAL.items():
        key, x, y, w, h = data["rect"]["t" + str(index)]
        if key != "t1" or h != 32:
            raise ValueError(name)
        yield name, sheet.crop((x, y, x+w, y+h))


SETTINGS = """Gameplay|Controls|Display|Audio|Content|Diagnostics|Back|Language|Player Sprites|Reset Defaults|Catch Up|Toggle Fire|Toggle Focus|Screen Mode|Quick Info|Boss Bar|FPS Counter|Rank Display|SFX|Sound Effect|Allow 200%|Performance|English|Japanese|OG|New|Top|Original|Sidebar|Playfield|Both|None|Modern|Press Key|A|B|X|Y|L|R|Start|error|startup|lifecycle|scene|frame|gpu|texture|memory|audio|input|replay|timing""".split("|")


# Ordered by EnemyNameAtlas sprite, including Last Words and Extra Keine.
CARDS = (
    ("Wriggle Nightbug", "Light Bug Wriggling in the Dark", "リグル・ナイトバグ", "闇に蠢く光の蟲"),
    ("Mystia Lorelei", "Night Sparrow Apparition", "ミスティア・ローレライ", "夜雀の怪"),
    ("Keine Kamishirasawa", "Half-Beast of Knowledge and History", "上白沢慧音", "知識と歴史の半獣"),
    ("Reimu Hakurei", "Shrine Maiden of Paradise", "博麗霊夢", "楽園の素敵な巫女"),
    ("Marisa Kirisame", "Ordinary Magician", "霧雨魔理沙", "普通の魔法使い"),
    ("Tewi Inaba", "Rabbit of the Earth", "因幡てゐ", "地上の兎"),
    ("Reisen Udongein Inaba", "Lunatic Moon Rabbit", "鈴仙・優曇華院・イナバ", "狂気の月の兎"),
    ("Eirin Yagokoro", "Brain of the Moon", "八意永琳", "月の頭脳"),
    ("Kaguya Houraisan", "Sinner of Eternity and the Instantaneous", "蓬莱山輝夜", "永遠と須臾の罪人"),
    ("Fujiwara no Mokou", "Figure of the Immortal", "藤原妹紅", "蓬莱の人の形"),
    ("Sakuya Izayoi", "Perfect and Elegant Maid", "十六夜咲夜", "完全で瀟洒な従者"),
    ("Youmu Konpaku", "Half-Human, Half-Phantom", "魂魄妖夢", "半人半霊"),
    ("Alice Margatroid", "Seven-Colored Puppeteer", "アリス・マーガトロイド", "七色の人形遣い"),
    ("Remilia Scarlet", "Eternally Young Scarlet Moon", "レミリア・スカーレット", "永遠に紅い幼き月"),
    ("Yuyuko Saigyouji", "Ghost of the Netherworld", "西行寺幽々子", "幽冥楼閣の亡霊少女"),
    ("Yukari Yakumo", "Youkai of Boundaries", "八雲紫", "境界の妖怪"),
    ("Keine Kamishirasawa", "History Eater", "上白沢慧音", "歴史喰い"),
)


def pack_cards(sheet, y, font_path):
    sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "th07-3ds/tools"))
    from menu_art import render_button
    regions = []
    for size, glow, offset in ((33, "#32152a", 1), (54, "#230c19", 0)):
        font = ImageFont.truetype(str(font_path), size)
        x = height = 0
        for card in CARDS:
            for text in card[offset::2]:
                tile = render_button(text, font, glow)
                if tile.width > 102:
                    tile = tile.resize((102, tile.height), Image.Resampling.LANCZOS)
                if x + tile.width > sheet.width:
                    y += height + 1
                    x = height = 0
                if y + tile.height > sheet.height:
                    raise ValueError("HUD atlas overflow")
                sheet.paste(tile, (x, y))
                regions.append((x, y, tile.width, tile.height))
                height = max(height, tile.height)
                x += tile.width + 1
        y += height + 1
    return regions


def build(source, font_path, gothic, output):
    labels = {name: restore(image) for name, image in originals(source)}
    font = ImageFont.truetype(str(font_path), 72, layout_engine=ImageFont.Layout.BASIC)
    # Preserve the title sprites on Main. All settings rows use the same ink.
    for name in ("Player", "BGM", "SlowMode", "Key Config", "On", "Off",
                 "Shot", "Bomb", "Slow", "Skip", "Pause"):
        labels[name] = render(name, font)
    labels["SettingsOption"] = render("Option", font)
    labels["SettingsStart"] = render("Start", font)
    version = json.loads(Path(__file__).resolve().parents[1].joinpath("updates.json").read_text())["version"]
    labels["version"] = render("Version " + version.removesuffix(".0"), font)
    labels["Check for Updates"] = render("Check for Updates", font)
    values = SETTINGS + list("0123456789") + [f"{i}%" for i in range(0, 201, 10)]
    for name in values:
        if name not in labels:
            labels[name] = render(name, font)
    translations = Path(__file__).with_name("menu_ja.txt").read_text("utf-8-sig")
    prompt = "Press any button"
    japanese = dict(line.split("|", 1) for line in translations.splitlines() if line)[prompt]
    labels["promptEn"] = render(prompt, font)
    labels["promptJa"] = render(japanese, font)
    sheet = Image.new("RGBA", (1024, 1024))
    positions = {}
    rows = [0] * (sheet.height // 56)
    for name, tile in sorted(labels.items(), key=lambda item: -item[1].width):
        x0, y0, x1, y1 = tile.getbbox()
        if not (x0 > 0 and y0 > 0 and x1 < tile.width and y1 < tile.height):
            raise ValueError(f"Clipped glow: {name}")
        row = next(i for i, x in enumerate(rows) if x+tile.width <= sheet.width)
        x, y = rows[row], row*56
        sheet.paste(tile, (x,y))
        positions[name] = (x,y,tile.width)
        rows[row] += tile.width
    cards = pack_cards(sheet, 56 * sum(bool(x) for x in rows), gothic)
    rgba = np.asarray(sheet)[:,:,::-1].copy().view("<u4")[:,:,0]
    tiled = rgba.reshape(128,2,2,2,128,2,2,2).transpose(0,4,1,5,2,6,3,7)
    data = zlib.compress(tiled.tobytes(),9)
    with output.open("w", encoding="ascii") as out:
        print("namespace Buttons { struct Label {const char *text; int x,y,w;};",file=out)
        print("constexpr struct Region {int x,y,w,h;} cards[]={", file=out)
        for region in cards:
            print("{%d,%d,%d,%d}," % region, file=out)
        print("};", file=out)
        print("constexpr Label labels[]={",file=out)
        for name,(x,y,w) in sorted(positions.items()):
            print(f'{{"{name}",{x},{y},{w}}},',file=out)
        print("}; constexpr unsigned char pixels[]={",file=out)
        for start in range(0,len(data),64):
            print(",".join(map(str,data[start:start+64]))+",",file=out)
        print("}; }",file=out)
    print(f"{len(labels)} labels, clear edges, {sum(bool(x) for x in rows)} rows")


if __name__ == "__main__":
    build(*map(Path,sys.argv[1:]))
