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
    "chest": (90, [(143, 97, 31), (230, 179, 61), (250, 232, 160)]),
}


def ramp(lum, stops):
    """Colour for a brightness in 0..1, interpolated along the stops."""
    n = len(stops) - 1
    f = min(max(lum, 0.0), 1.0) * n
    i = min(int(f), n - 1)
    t = f - i
    a, b = stops[i], stops[i + 1]
    return tuple(int(round(a[k] + (b[k] - a[k]) * t)) for k in range(3))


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


def main():
    sheet = Image.open(SRC / "Tilemap" / "tilemap.png").convert("RGBA")
    (ART / "pack_source").mkdir(parents=True, exist_ok=True)
    assets_path = ART / "assets.json"
    assets = json.loads(assets_path.read_text(encoding="utf-8"))
    done = {}
    for name, (index, stops) in IMPORTS.items():
        src = tile_at(sheet, index)
        if name == "wall_face":  # one source file for the wall tiles
            src.save(ART / "pack_source" / f"tiny_dungeon_{index:03d}.png")
        out_rel = f"tiles/{name}.png"
        recolour(src, stops).save(ART / out_rel)
        assets["tiles"][name] = out_rel
        done.setdefault(index, []).append(name)
    if 90 in done:
        tile_at(sheet, 90).save(ART / "pack_source" / "tiny_dungeon_090.png")
    assets_path.write_text(json.dumps(assets, indent=1), encoding="utf-8")
    # The import is not in generated.json, so gen_art.py skips these names and never overwrites them.
    print("imported", ", ".join(sorted(IMPORTS)))


if __name__ == "__main__":
    main()
