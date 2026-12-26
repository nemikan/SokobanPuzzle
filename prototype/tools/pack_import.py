"""Imports the tiles we take from Kenney's Tiny Dungeon pack (CC0), recoloured to our palette.

Run after gen_art.py, from the project root:
    python prototype/tools/pack_import.py "C:/path/to/kenney_tiny-dungeon"

The pack folder is only read. Each imported tile is recoloured by brightness onto a colour ramp
(dark -> light), so it matches the rest of the game. The untouched source tiles are copied to
prototype/art/pack_source/ so the import can be checked, and CREDITS.md in prototype/art names the source.
Needs Pillow (pip install pillow).
"""
import json
import sys
from pathlib import Path

from PIL import Image

ART = Path(__file__).resolve().parents[1] / "art"
SRC = Path(sys.argv[1] if len(sys.argv) > 1 else "C:/Users/nemik/Downloads/kenney_tiny-dungeon")
SHEET = 12  # tiles per row in Tilemap/tilemap.png
PITCH = 17  # 16px tile plus 1px spacing

# name -> (source tile index in the pack's tilemap, colour ramp from dark to light, as (r, g, b))
IMPORTS = {
    "wall_face": (40, [(51, 56, 77), (76, 84, 107), (117, 128, 158)]),
    "wall_face_w": (40, [(51, 56, 77), (76, 84, 107), (117, 128, 158)]),
    "wall_face_e": (40, [(51, 56, 77), (76, 84, 107), (117, 128, 158)]),
    "wall_face_we": (40, [(51, 56, 77), (76, 84, 107), (117, 128, 158)]),
    "wall_block": (40, [(51, 56, 77), (76, 84, 107), (117, 128, 158)]),
    "wall_cap": (40, [(51, 56, 77), (76, 84, 107), (117, 128, 158)]),
    "chest": (90, [(90, 50, 18), (232, 170, 50), (255, 240, 170)]),
}
# Brightness and foot tweaks so walls read as blocks: a bright cap on the top, a dark foot,
# and a darker tone for the sides that face away from the player.
WALL_TWEAK = {
    "wall_face": ("cap_foot", 0.0),
    "wall_block": ("cap_foot", 0.0),
    "wall_cap": ("cap", 0.0),
    "wall_face_w": ("away", 0.2),
    "wall_face_e": ("away", 0.2),
    "wall_face_we": ("away", 0.35),
}
# Items: a pack tile used as-is, named by the item it stands for.
ITEM_IMPORTS = {"hammer": 117}


def ramp(lum, stops):
    """Colour for a brightness in 0..1, interpolated along the stops."""
    n = len(stops) - 1
    f = min(max(lum, 0.0), 1.0) * n
    i = min(int(f), n - 1)
    t = f - i
    a, b = stops[i], stops[i + 1]
    return tuple(int(round(a[k] + (b[k] - a[k]) * t)) for k in range(3))


def shade_rows(img, rows, target, amount):
    """Mixes the given rows of pixels toward target (r, g, b) by amount 0..1, keeping their alpha."""
    px = img.load()
    for y in rows:
        for x in range(img.width):
            r, g, b, a = px[x, y]
            if a:
                px[x, y] = (
                    int(round(r + (target[0] - r) * amount)),
                    int(round(g + (target[1] - g) * amount)),
                    int(round(b + (target[2] - b) * amount)),
                    a,
                )
    return img


def outline(img, colour=(21, 15, 20)):
    """Adds a one-pixel dark outline around the opaque shape (a transparent pixel next to it becomes outline)."""
    src = img.copy()
    px = src.load()
    out = img.load()
    w, h = img.size
    for y in range(h):
        for x in range(w):
            if px[x, y][3]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and px[nx, ny][3]:
                    out[x, y] = colour + (255,)
                    break
    return img


def tile_at(sheet, index):
    x, y = index % SHEET, index // SHEET
    return sheet.crop((x * PITCH, y * PITCH, x * PITCH + 16, y * PITCH + 16))


def recolour(tile, stops):
    out = Image.new("RGBA", tile.size)
    px = tile.load()
    po = out.load()
    for y in range(tile.height):
        for x in range(tile.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            cr, cg, cb = ramp(lum, stops)
            po[x, y] = (cr, cg, cb, a)
    return out


HERO_TILE = 85  # the Tiny Dungeon hero (front view); E/W/N are built from it, see README
PLAYER_ROWS = ["S", "W", "E", "N"]  # row order of player.png, as zone.gd reads it
FRAMES = ["idle", "walkA", "walkB", "pushA", "pushB"]  # column order


def hero_sheet(hero):
    """5 columns (idle, walk A, walk B, push A, push B) by 4 rows (S, W, E, N) of 16px frames.

    The pack's hero faces the viewer only, so W is a mirror of S, E reuses S with a lean to the right,
    and N is S darkened (the back of the head is not drawn). Walk frames bob up one pixel, and push frames
    lean into the direction of the push.
    """
    sheet = Image.new("RGBA", (80, 64), (0, 0, 0, 0))

    def shift(img, dx, dy):
        out = Image.new("RGBA", img.size, (0, 0, 0, 0))
        out.paste(img, (dx, dy), img)
        return out

    s_base = hero
    rows = {
        "S": {"idle": s_base, "walkA": shift(s_base, 0, -1), "walkB": s_base, "pushA": shift(s_base, 0, 0), "pushB": shift(s_base, 0, -1)},
        "W": {},
        "E": {},
        "N": {},
    }
    w_base = hero.transpose(Image.FLIP_LEFT_RIGHT)
    rows["W"] = {"idle": w_base, "walkA": shift(w_base, 0, -1), "walkB": w_base, "pushA": shift(w_base, -1, 0), "pushB": shift(w_base, -1, -1)}
    rows["E"] = {"idle": s_base, "walkA": shift(s_base, 0, -1), "walkB": s_base, "pushA": shift(s_base, 1, 0), "pushB": shift(s_base, 1, -1)}
    n_base = Image.new("RGBA", hero.size, (0, 0, 0, 0))
    for x in range(16):
        for y in range(16):
            r, g, b, a = s_base.getpixel((x, y))
            if a:
                n_base.putpixel((x, y), (int(r * 0.7), int(g * 0.7), int(b * 0.7), a))
    rows["N"] = {"idle": n_base, "walkA": shift(n_base, 0, -1), "walkB": n_base, "pushA": shift(n_base, 0, 0), "pushB": shift(n_base, 0, -1)}
    for r, d in enumerate(PLAYER_ROWS):
        for c, f in enumerate(FRAMES):
            sheet.paste(rows[d][f], (c * 16, r * 16), rows[d][f])
    return sheet


def main():
    sheet = Image.open(SRC / "Tilemap" / "tilemap.png").convert("RGBA")
    (ART / "pack_source").mkdir(parents=True, exist_ok=True)
    assets_path = ART / "assets.json"
    assets = json.loads(assets_path.read_text(encoding="utf-8"))
    done = {}
    for name, (index, stops) in IMPORTS.items():
        src = tile_at(sheet, index)
        if index == 40:  # one source file for the wall tiles
            src.save(ART / "pack_source" / f"tiny_dungeon_{index:03d}.png")
        img = recolour(src, stops)
        kind, amount = WALL_TWEAK.get(name, (None, 0.0))
        if kind == "cap_foot":
            shade_rows(img, [0, 1], (150, 160, 190), 0.5)
            shade_rows(img, [14, 15], (40, 44, 62), 0.6)
        elif kind == "cap":
            shade_rows(img, range(0, 6), (150, 160, 190), 0.45)
        elif kind == "away":
            shade_rows(img, range(16), (40, 44, 62), amount)
        if name == "chest":
            outline(img)
        out_rel = f"tiles/{name}.png"
        img.save(ART / out_rel)
        assets["tiles"][name] = out_rel
        done.setdefault(index, []).append(name)
    for name, index in ITEM_IMPORTS.items():
        src = tile_at(sheet, index)
        src.save(ART / "pack_source" / f"tiny_dungeon_{index:03d}.png")
        out_rel = f"items/{name}.png"
        src.save(ART / out_rel)
        assets["items"][name] = out_rel
    if 90 in done:
        tile_at(sheet, 90).save(ART / "pack_source" / "tiny_dungeon_090.png")
    assets_path.write_text(json.dumps(assets, indent=1), encoding="utf-8")
    # The import is not in generated.json, so gen_art.py skips these names and never overwrites them.
    hero = tile_at(sheet, HERO_TILE)
    hero_sheet(hero).save(ART / "player.png")
    print("imported", ", ".join(sorted(list(IMPORTS) + list(ITEM_IMPORTS))), "and player.png")


if __name__ == "__main__":
    main()
