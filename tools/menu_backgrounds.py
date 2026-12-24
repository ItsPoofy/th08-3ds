"""Pack four 320x240 Photoshop exports into a 3DS RGBA8 texture."""
from pathlib import Path
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont


def title_prompt(text, font):
    # Match title01's 32-pixel rows, white face, two-pixel keyline and pink halo.
    scale = 8
    size = (320 * scale, 32 * scale)
    face = Image.new("L", size)
    outline = Image.new("L", size)
    left, top, right, bottom = font.getbbox(text)
    if right - left > 306 * scale or bottom - top > 24 * scale:
        raise ValueError(f"Title prompt exceeds the button area: {text}")
    origin = ((size[0] - right - left) // 2, (size[1] - bottom - top) // 2)
    ImageDraw.Draw(face).text(origin, text, font=font, fill=255)
    ImageDraw.Draw(outline).text(origin, text, font=font, fill=255, stroke_width=2 * scale)
    button = Image.new("RGBA", size, "#ffbbee")
    button.putalpha(outline.filter(ImageFilter.GaussianBlur(4 * scale)))
    button.paste("black", (0, 0, *size), outline)
    button.paste("white", (0, 0, *size), face)
    rgba = np.asarray(button.resize((320, 32), Image.Resampling.LANCZOS))
    # The native title sprites have four bits per channel.
    return ((rgba >> 4) * 17)[:, :, ::-1].copy().view("<u4")[:, :, 0]


def pack(output, font_path, sources):
    atlas = np.zeros((512, 1024), dtype="<u4")
    for index, source in enumerate(sources):
        with Image.open(source) as image:
            if image.size != (320, 240):
                raise ValueError(f"Expected a 320x240 screen in {source}")
            rgba = np.asarray(image.convert("RGBA"))
            pixels = rgba[:, :, ::-1].copy().view("<u4")[:, :, 0]
        x, y = index % 2 * 320, index // 2 * 240
        atlas[y:y+240, x:x+320] = pixels
    # Both translations fit the unused final 32 rows.
    font = ImageFont.truetype(str(font_path), 186)
    translations = Path(__file__).with_name("menu_ja.txt").read_text(encoding="utf-8-sig")
    labels = dict(line.split("|", 1) for line in translations.splitlines() if line)
    prompt = "Press any button"
    atlas[480:, :320] = title_prompt(prompt, font)
    atlas[480:, 320:640] = title_prompt(labels[prompt], font)
    tiled = atlas.reshape(64, 2, 2, 2, 128, 2, 2, 2).transpose(0, 4, 1, 5, 2, 6, 3, 7)
    with output.open("w", encoding="ascii") as header:
        print("constexpr unsigned backgroundPixels[] = {", file=header)
        for line in tiled.reshape(-1, 32):
            print(",".join(map(str, line)) + ",", file=header)
        print("};", file=header)


if __name__ == "__main__":
    pack(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3:])
