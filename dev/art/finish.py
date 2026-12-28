#!/usr/bin/env python3
"""Turns a drawn picture into one the mod ships: clean edges, the right size, few bytes. The original is never changed.

    python3 dev/art/finish.py cover|face|piece <original.png> <name>       writes scenario_box/art/<folder>/<name>.png
    python3 dev/art/finish.py look <picture.png>... <sheet.png>            puts pictures on dark, white and light blue
    python3 dev/art/finish.py sizes                                        what all of them weigh

`--out <file.png>` writes somewhere else. Needs Pillow, numpy and imagequant (pip install pillow numpy imagequant)."""
import io
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ART = Path(__file__).resolve().parents[2] / "scenario_box/art"
KINDS = {                       # folder, largest size, most bytes
    "cover": ("pages", (720, 486), 240_000),      # the page shows it about 500 wide. Under 256 colours olive green turns brown
    "face": ("people", (300, 360), 45_000),
    "piece": ("editor", (224, 224), 22_000),
}
ALL = 8_000_000
FAINT, SOLID = 10, 245          # the drawing program leaves a faint veil around things, and holes too small to see inside them


def opened(path):
    """The picture with a clean alpha channel, cut to what is in it."""
    image = Image.open(path)
    if image.mode != "RGBA":
        sys.exit(f"{path}: no transparency in it ({image.mode}).")
    pixels = np.array(image)
    alpha = pixels[..., 3].astype(np.float32)
    pixels[..., 3] = (np.clip((alpha - FAINT) / (SOLID - FAINT), 0, 1) * 255).round().astype(np.uint8)
    pixels[pixels[..., 3] == 0] = 0
    corners = [pixels[y, x, 3] for y in (0, -1) for x in (0, -1)]
    if min(corners[:2]) > 0 or (pixels[..., 3] == 0).mean() < 0.02:
        sys.exit(f"{path}: the background isn't transparent.")
    image = Image.fromarray(pixels)
    # Single specks far away from the subject must not decide where it ends.
    inside = pixels[..., 3] > 40
    rows, columns = np.where(inside.sum(1) > 2)[0], np.where(inside.sum(0) > 2)[0]
    return image.crop((columns[0], rows[0], columns[-1] + 1, rows[-1] + 1))


def scaled(image, size):
    # Pillow scales RGBA with its alpha taken into account, so no dark fringe comes in.
    return image.resize((max(1, round(size[0])), max(1, round(size[1]))), Image.LANCZOS)


def framed(kind, image):
    wide, high = KINDS[kind][1]
    if kind == "cover":
        by = min(wide / image.width, high / image.height, 1)
        return scaled(image, (image.width * by, image.height * by))
    made = Image.new("RGBA", (wide, high))
    if kind == "piece":         # centred, with a little room
        by = min(wide, high) * 0.96 / max(image.size)
        part = scaled(image, (image.width * by, image.height * by))
        made.paste(part, ((wide - part.width) // 2, (high - part.height) // 2))
        return made
    # A face stands on the lower edge, its shoulders may run out at the sides.
    by = high * 0.93 / image.height
    pixels = np.array(image)[..., 3] > 40
    # Where the drawing ended, a shoulder is cut off straight. Such an edge has to lie outside, or it hangs in the air.
    cut = [pixels[:, side].any(1).sum() > image.height * 0.04 for side in (slice(0, 3), slice(-3, None))]
    if all(cut):
        by = max(by, wide / image.width)
    part = scaled(image, (image.width * by, image.height * by))
    top = np.array(part)[: int(part.height * 0.4), :, 3] > 40
    middle = int(np.where(top.any(0))[0].mean()) if top.any() else part.width // 2
    left = wide // 2 - middle
    if cut[0]:
        left = min(left, 0)
    if cut[1]:
        left = max(left, wide - part.width)
    made.paste(part, (left, max(high - part.height, round(high * 0.05))))
    return made


def packed(image, most):
    """The best quality that stays below `most` bytes."""
    import imagequant
    for colours in (256, 192, 128, 96, 64, 48):
        file = io.BytesIO()
        imagequant.quantize_pil_image(image, dithering_level=0.8, max_colors=colours).save(file, "PNG", optimize=True)
        if file.tell() <= most:
            return file.getvalue(), colours
    sys.exit(f"It stays above {most} bytes even with few colours.")


def look(paths, to):
    side = 300
    sheet = Image.new("RGB", (side * len(paths), side * 3))
    for row, ground in enumerate(["#0A0F15", "#FFFFFF", "#6FB0FF"]):
        for column, path in enumerate(paths):
            image = Image.open(path).convert("RGBA")
            image.thumbnail((side - 16, side - 16), Image.LANCZOS)
            field = Image.new("RGBA", (side, side), ground)
            field.alpha_composite(image, ((side - image.width) // 2, (side - image.height) // 2))
            sheet.paste(field.convert("RGB"), (column * side, row * side))
    sheet.save(to)


def sizes():
    files = sorted(ART.rglob("*.png"))
    total = sum(f.stat().st_size for f in files)
    for folder in sorted({f.parent for f in files}):
        inside = [f.stat().st_size for f in files if f.parent == folder]
        print(f"{folder.name:10} {len(inside):3} pictures {sum(inside) / 1000:8.0f} KB")
    print(f"together   {len(files):3} pictures {total / 1000:8.0f} KB of {ALL // 1000}")
    return total > ALL


def main(words):
    out = None
    if "--out" in words:
        at = words.index("--out")
        out = Path(words[at + 1])
        words = words[:at] + words[at + 2:]
    if words == ["sizes"]:
        return sizes()
    if len(words) >= 3 and words[0] == "look":
        return look(words[1:-1], words[-1])
    if len(words) != 3 or words[0] not in KINDS:
        sys.exit(__doc__)
    folder, _size, most = KINDS[words[0]]
    data, colours = packed(framed(words[0], opened(words[1])), most)
    to = out or ART / folder / f"{words[2]}.png"
    to.parent.mkdir(parents=True, exist_ok=True)
    to.write_bytes(data)
    print(f"{to.name}: {len(data) / 1000:.0f} KB, {colours} colours")


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
