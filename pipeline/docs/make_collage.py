"""A collage for the website's background: the intro's places in a ring, the cabin in the middle.

Takes the clean frames from the screenshot demo's plates mode (no UI):

    godot --path . -- --demo <plates dir> --plates
    python pipeline/docs/make_collage.py <plates dir> <out dir>

The game draws at 480x270, so a 4x4 grid of frames is exactly 1920x1080. The cabin fills the middle
2x2 (drawn at 2x) and twelve intro frames go round it, clockwise from the top left, two per place in
the order the intro visits them. Every frame is scaled by whole numbers with nearest-neighbour, so the
pixels stay square. Writes, at 1920x1080 and 3840x2160:
    collage_<size>.png        the collage
    collage_<size>_dim.png    darkened towards the middle, for text over it
    collage_<size>.webp / .jpg   smaller copies for the web
Needs Pillow.
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

W, H = 480, 270
GUTTER = 2                       # px at 1080p between frames (drawn over their edges)
GUTTER_COL = (20, 14, 18)        # the game's darkest panel colour

## the ring, clockwise from the top left: plate names (plate_<beat>_<a|b|c> or plate_cabin_<x>)
RING = [
    "plate_00_b",   # the ocean at dawn
    "plate_02_b",   # the reef, still alive
    "plate_03_b",   # the city's smokestacks
    "plate_04_c",   # the reef bleaching
    "plate_05_a",   # the city in the storm
    "plate_06_c",   # the city under water
    "plate_07_b",   # the cabins on the ridges
    "plate_08_a",   # the globe
    "plate_09_b",   # one cabin in the rain
    "plate_12_a",   # closer, the light on
    "plate_12_b",   # dawn over it
    "plate_13_a",   # the sun up (and round to the ocean again)
]
CABIN = "plate_cabin_+0.0"
## the ring's cells on the 4x4 grid, clockwise from the top left, in RING's order
CELLS = [(0, 0), (1, 0), (2, 0), (3, 0), (3, 1), (3, 2),
         (3, 3), (2, 3), (1, 3), (0, 3), (0, 2), (0, 1)]


def load(plates: Path, name: str) -> Image.Image:
    im = Image.open(plates / f"{name}.png").convert("RGB")
    if im.size != (W, H):
        im = im.resize((W, H), Image.NEAREST)
    return im


def collage(plates: Path, ring: list, cabin: str) -> Image.Image:
    out = Image.new("RGB", (W * 4, H * 4), GUTTER_COL)
    for name, (cx, cy) in zip(ring, CELLS):
        out.paste(load(plates, name), (cx * W, cy * H))
    out.paste(load(plates, cabin).resize((W * 2, H * 2), Image.NEAREST), (W, H))
    d = ImageDraw.Draw(out)
    g = GUTTER
    for i in range(1, 4):                            # the grid's lines, but not through the cabin
        x = i * W
        if i == 2:
            d.rectangle([x - g // 2, 0, x + g // 2 - 1, H - 1], fill=GUTTER_COL)
            d.rectangle([x - g // 2, 3 * H, x + g // 2 - 1, 4 * H - 1], fill=GUTTER_COL)
        else:
            d.rectangle([x - g // 2, 0, x + g // 2 - 1, 4 * H - 1], fill=GUTTER_COL)
        y = i * H
        if i == 2:
            d.rectangle([0, y - g // 2, W - 1, y + g // 2 - 1], fill=GUTTER_COL)
            d.rectangle([3 * W, y - g // 2, 4 * W - 1, y + g // 2 - 1], fill=GUTTER_COL)
        else:
            d.rectangle([0, y - g // 2, 4 * W - 1, y + g // 2 - 1], fill=GUTTER_COL)
    # a slightly heavier frame round the cabin
    d.rectangle([W - g, H - g, 3 * W + g - 1, 3 * H + g - 1], outline=GUTTER_COL, width=g * 2)
    return out


def dimmed(im: Image.Image) -> Image.Image:
    """darker towards the middle (where a page's text sits), the ring left brighter"""
    w, h = im.size
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).ellipse([w * 0.12, h * 0.08, w * 0.88, h * 0.92], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(w / 14))
    mask = mask.point(lambda v: 90 + v * 0.45)       # 35% dark at the edge, ~80% in the middle
    black = Image.new("RGB", (w, h), (8, 6, 8))
    return Image.composite(black, im, mask)


def main() -> None:
    plates, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    base = collage(plates, RING, CABIN)
    for scale in (1, 2):
        im = base if scale == 1 else base.resize((base.width * 2, base.height * 2), Image.NEAREST)
        tag = f"{im.width}x{im.height}"
        for suffix, img in (("", im), ("_dim", dimmed(im))):
            img.save(out / f"collage_{tag}{suffix}.png", optimize=True)
            img.save(out / f"collage_{tag}{suffix}.webp", quality=90, method=6)
            img.save(out / f"collage_{tag}{suffix}.jpg", quality=90, optimize=True, progressive=True)
    print("wrote", out)


if __name__ == "__main__":
    main()
