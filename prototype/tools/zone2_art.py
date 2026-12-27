"""Art for zone 2, the Waterworks: blue-green stone, running water, dry channels, the sluice wheel and the Valve Handle.

Walls and the crate are recoloured from the images in art/tiles (made by gen_art.py and pack_import.py); the rest is drawn
here with gen_art's pixel tools. Writes art/tiles/w2_*.png, water, bed and wheel tiles, art/items/handle.png, and adds the
names to art/assets.json. Needs Pillow. Run from the project root:  python prototype/tools/zone2_art.py
"""
import json
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_art import ASSETS, MASK, OUT, OUTLINE, S, Img, _mask, finish_icon, hexc, mix  # noqa: E402
from pack_import import recolour  # noqa: E402

WALLS = [(16, 30, 38), (38, 68, 76), (74, 116, 120), (158, 200, 190)]
FLOOR = [hexc(c) for c in ("#93a8a0", "#8da29b", "#98ada4", "#879c96", "#90a59d", "#8b9f98")]
BRASS, BRASS_L, BRASS_D = hexc("#c98f34"), hexc("#f0c866"), hexc("#6e4514")
WATER, WATER_L, FOAM = hexc("#2d7ea3"), hexc("#58abc6"), hexc("#bfe9ee")
DEEP, DEEP_L = hexc("#1c5478"), hexc("#357a9c")
BED, BED_D, BED_L = hexc("#5d655f"), hexc("#474e4b"), hexc("#767e74")


def floor(v):
    """Large flagstones: each tile is one slab, chipped or mossy in some variants."""
    t, base = Img(S, S), FLOOR[v]
    t.fill(0, 0, S, S, base)
    t.fill(0, 0, S, 1, mix(base, (255, 255, 255), 0.16))
    t.fill(0, 0, 1, S, mix(base, (255, 255, 255), 0.10))
    t.fill(S - 1, 0, 1, S, mix(base, (20, 50, 55), 0.24))
    t.fill(0, S - 1, S, 1, mix(base, (20, 50, 55), 0.24))
    dark, moss = mix(base, (30, 60, 62), 0.22), mix(base, (70, 120, 70), 0.45)
    if v == 1:
        for x, y in ((4, 11), (5, 10), (6, 10), (7, 9)):
            t.set(x, y, dark)
    if v == 3:
        for x, y in ((14, 14), (13, 14), (14, 13), (12, 14), (14, 12)):
            t.set(x, y, moss)
    if v == 4:
        for x, y in ((10, 4), (11, 5), (11, 6)):
            t.set(x, y, dark)
    if v == 5:
        for x, y in ((1, 1), (2, 1), (1, 2), (3, 1)):
            t.set(x, y, moss)
    return t


def water(frame, base, light):
    """One of four frames. The ripples drift east and wrap at the tile's edge, so neighbouring tiles join up."""
    t = Img(S, S)
    t.fill(0, 0, S, S, base)
    for y, x0, n, step in ((2, 1, 5, 1), (6, 9, 6, 2), (10, 3, 4, 1), (13, 11, 5, 2)):
        for i in range(n):
            t.set((x0 + i + frame * 4 // (3 - step)) % S, y, light)
        t.set((x0 + 1 + frame * 4 // (3 - step)) % S, y + 1, mix(base, light, 0.4))
    return t


def bed():
    """A drained channel: dark wet gravel, low enough in tone that it never reads as floor or as a pit."""
    t = Img(S, S)
    t.fill(0, 0, S, S, BED)
    for x, y in ((2, 3), (9, 2), (13, 6), (5, 8), (11, 11), (3, 13), (14, 14), (7, 5)):
        t.set(x, y, BED_L)
        t.set(x, y + 1, BED_D)
    for x, y in ((6, 12), (12, 4), (1, 9), (9, 14)):
        t.set(x, y, BED_D)
    t.fill(6, 9, 3, 1, mix(BED, WATER_L, 0.45))
    return t


def post(t):
    t.fill(5, 9, 6, 6, hexc("#5a6a70"))
    t.fill(5, 9, 6, 1, hexc("#8fa3a6"))
    t.fill(4, 13, 8, 2, hexc("#3f4c52"))


def wheel(turned):
    t = Img(S, S)
    post(t)
    t.ring(8, 6, 5, BRASS)
    for a, b in ((((8, 1), (8, 11)), ((3, 6), (13, 6))) if not turned else (((4, 2), (12, 10)), ((4, 10), (12, 2)))):
        t.line(*a, *b, BRASS_L)
    t.circle(8, 6, 1, hexc("#c0392f"))
    t.outline(OUTLINE)
    return t


def spindle():
    t = Img(S, S)
    post(t)
    t.fill(7, 4, 2, 5, BRASS_D)
    t.fill(6, 3, 4, 3, BRASS)
    t.fill(6, 3, 4, 1, BRASS_L)
    t.outline(OUTLINE)
    return t


def gate():
    """Iron bars in a stone frame, on this zone's floor."""
    t = floor(0)
    t.fill(1, 1, S - 2, S - 2, hexc("#3f4c52"))
    t.fill(2, 2, S - 4, S - 4, hexc("#141c20"))
    for x in (4, 7, 10):
        t.fill(x, 2, 2, S - 4, hexc("#8fa3a6"))
        t.fill(x + 1, 2, 1, S - 4, hexc("#5a6a70"))
    t.fill(2, 7, S - 4, 2, BRASS)
    t.fill(2, 8, S - 4, 1, BRASS_D)
    return t


def exit_tile():
    t = floor(2)
    t.circle(8, 8, 6, hexc("#f2c94c"))
    t.circle(8, 8, 4, hexc("#fff27a"))
    t.circle(7, 7, 1, (255, 255, 255, 255))
    return t


def handle_icon():
    ring = _mask(); ring.ring(8, 8, 6, MASK)
    spokes = _mask(); spokes.line(8, 3, 8, 13, MASK); spokes.line(3, 8, 13, 8, MASK)
    hub = _mask(); hub.circle(8, 8, 2, MASK)
    return finish_icon([(ring, BRASS), (spokes, BRASS), (hub, hexc("#c0392f"))])


def crate_float():
    """The crate, sunk by a quarter: water covers its foot, with a line of foam where it meets the wood."""
    crate = Image.open(OUT / "tiles" / "crate.png").convert("RGBA")
    out = Image.new("RGBA", (S, S))
    out.paste(crate.crop((0, 0, S, S - 4)), (0, 3))
    for x in range(1, S - 1):
        out.putpixel((x, S - 2), FOAM if x % 5 else WATER_L)
        out.putpixel((x, S - 1), WATER)
    return out


def main():
    made = {f"w2_floor{v}": floor(v) for v in range(6)}
    for f in range(4):
        made[f"water{f}"] = water(f, WATER, WATER_L)
        made[f"pool{f}"] = water(f, DEEP, DEEP_L)
    made |= {"bed": bed(), "wheel": wheel(False), "wheel_turn": wheel(True), "spindle": spindle(), "w2_gate": gate(), "w2_exit": exit_tile()}
    assets = json.loads(ASSETS.read_text(encoding="utf-8"))
    for name, img in made.items():
        img.to_png(OUT / "tiles" / f"{name}.png")
        assets["tiles"][name] = f"tiles/{name}.png"
    crate_float().save(OUT / "tiles" / "crate_float.png")
    assets["tiles"]["crate_float"] = "tiles/crate_float.png"
    for name in ("wall_face", "wall_face_w", "wall_face_e", "wall_face_we", "wall_block", "wall_cap"):
        src = Image.open(OUT / "tiles" / f"{name}.png").convert("RGBA")
        recolour(src, WALLS).save(OUT / "tiles" / f"w2_{name}.png")
        assets["tiles"][f"w2_{name}"] = f"tiles/w2_{name}.png"
    handle_icon().to_png(OUT / "items" / "handle.png")
    assets["items"]["handle"] = "items/handle.png"
    ASSETS.write_text(json.dumps(assets, indent=1), encoding="utf-8")
    print(f"wrote {len(made) + 8} images under {OUT}")


if __name__ == "__main__":
    main()
