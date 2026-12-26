"""Hero sheets. Each hero is one PNG in art/heroes/: 5 columns (idle, walk A, walk B, push A, push B) by
4 rows (S, W, E, N) of 16px frames, read by zone.gd. Add a hero by adding a builder here, a line in MAIN, and an
entry under "heroes" in art/assets.json; then set "active_hero" to its id.

Knight (the first hero, from Kenney's Tiny Dungeon, CC0): S is the pack's own front view. E (side) and N (back) are
drawn here from masks in the same style as the item icons, so they share the shading and outline. W is E mirrored.
Run from the project root:  python prototype/tools/heroes.py
"""
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_art as g  # noqa: E402

ART = Path(__file__).resolve().parents[1] / "art"
PACK = Path("C:/Users/nemik/Downloads/kenney_tiny-dungeon/Tilemap/tilemap.png")
KNIGHT_TILE = 97  # the open-faced knight in the pack (the coordinator's hero 7)
def hexc_rgb(h):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


M = g.MASK
# the front view's own palette, read from the pack's knight, so every direction matches it
OUTLINE = g.hexc("#3c243c")
HELM_L = g.hexc("#ccccE4".replace("E", "e"))
HELM_M = g.hexc("#849cb4")
HELM_D = g.hexc("#546c84")
BAR = g.hexc("#2c3446")
SKIN = g.hexc("#e49c6c")
EYE = g.hexc("#243c24")
TABARD = g.hexc("#3f5fa8")
BELT = g.hexc("#6b4a2b")


def _mask():
    return g.Img(16, 16)


def _finish(parts):
    g.ICON_OUT = OUTLINE  # the outline colour of the front view
    return g.finish_icon(parts)


def _to_pil(img):
    out = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    for y in range(16):
        for x in range(16):
            r, gg, b, a = img.px[y][x]
            if a:
                out.putpixel((x, y), (r, gg, b, a))
    return out


def _front(tile=None):
    tiles = Image.open(PACK).convert("RGBA")
    t = KNIGHT_TILE if tile is None else tile
    x, y = t % 12, t // 12
    return tiles.crop((x * 17, y * 17, x * 17 + 16, y * 17 + 16))


FACE_ROWS = range(4, 10)  # the open faceplate of the front view, rows 4..9
# the front sprite's own colours (sampled from the pack's knight, not approximated)
SKIN = [(225, 154, 101), (247, 194, 130)]
EYE = (38, 43, 68)
HELM_MID = (139, 155, 180)
HELM_LIGHT = (204, 204, 228)


def _rgb(img, x, y):
    return img.getpixel((x, y))[:3]


def _face_xs(img, y):
    return [x for x in range(16) if img.getpixel((x, y))[3] and (_rgb(img, x, y) in SKIN or _rgb(img, x, y) == EYE)]


def _recipe_side(front, cover=None):
    """Side view from the front sprite. Only one eye stays, the one nearest the leading edge (east). The trailing
    third of the face (west) is covered by helm grey. The face then moves 1 px east, and the rest of the sprite stays."""
    out = front.copy()
    for y in FACE_ROWS:
        xs = _face_xs(front, y)
        if not xs:
            continue
        lo, hi = min(xs), max(xs)
        cut = lo + (hi - lo + 1) // 3  # the trailing third
        eyes = [x for x in xs if _rgb(front, x, y) == EYE]
        keep_eye = max(eyes) if eyes else None
        for x in xs:
            out.putpixel((x, y), (0, 0, 0, 0))
        for x in xs:
            if x < cut:
                continue  # covered by helm
            r, gg, b = _rgb(front, x, y)
            if (r, gg, b) == EYE and x != keep_eye:
                continue  # the far eye goes
            nx = min(15, x + 1)
            out.putpixel((nx, y), front.getpixel((x, y)))
        for x in range(lo, cut):
            out.putpixel((x, y), (cover if cover else HELM_MID) + (255,))
    return out


def _recolour(img, colour_map):
    """Swaps exact colours of the pack's sprite for ours (for example the shirt becomes a red cloak)."""
    out = img.copy()
    for y in range(16):
        for x in range(16):
            px = img.getpixel((x, y))
            key = px[:3]
            if px[3] and key in colour_map:
                out.putpixel((x, y), colour_map[key] + (255,))
    return out


def _recipe_back(front, fill=None, extra=None):
    """Back view from the front sprite: the open face is filled with the hood or helm colours (fill), the belt and
    everything else stay. For the knight the fill is helm grey; the wizard's hat covers the face in its own purples."""
    light, mid = fill if fill else (HELM_LIGHT, HELM_MID)
    out = front.copy()
    for y in FACE_ROWS:
        for x in _face_xs(front, y):
            out.putpixel((x, y), (light if (x + y) % 2 == 0 else mid) + (255,))
    # extra: (rows, colour map) for parts that hide from behind too, such as a beard under the hat
    if extra:
        rows, cmap = extra
        for y in rows:
            for x in range(16):
                px = front.getpixel((x, y))
                if px[3] and px[:3] in cmap:
                    out.putpixel((x, y), cmap[px[:3]] + (255,))
    return out


def _foot(img, left):
    """Raises one foot (the left or the right) by 1 px; everything above the feet stays where it is."""
    out = img.copy()
    xs = range(0, 8) if left else range(8, 16)
    feet = [(x, y) for x in xs for y in (14, 15) if img.getpixel((x, y))[3]]
    for x, y in feet:
        out.putpixel((x, y), (0, 0, 0, 0))
    for x, y in feet:
        out.putpixel((x, y - 1), img.getpixel((x, y)))
    return out


def _push(img, dx):
    """Body shifted 1 px toward the crate; the feet stay on the floor."""
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    upper = img.crop((0, 0, 16, 14))
    out.paste(upper, (dx, 0), upper)
    out.paste(img.crop((0, 14, 16, 16)), (0, 14), img.crop((0, 14, 16, 16)))
    return out


def _frames(front, facing):
    """Every frame starts from the front sprite's pixels. idle; walk A and B raise the left and right foot;
    push A and B lean the body 1 px toward the crate, with the feet still on the floor."""
    idle = front
    dx = {"E": 1, "W": -1, "S": 0, "N": 0}[facing]
    return {
        "idle": idle,
        "walkA": _foot(idle, left=True),
        "walkB": _foot(idle, left=False),
        "pushA": _push(idle, dx) if dx else _push(idle, 0),
        "pushB": _push(_foot(idle, left=False), dx) if dx else _push(_foot(idle, left=False), 0),
    }


def build_hero(tile, back_fill=None, front_map=None, back_extra=None, side_cover=None):
    front = _front(tile).convert("RGBA")
    if front_map:
        front = _recolour(front, front_map)
    side = _recipe_side(front, side_cover)
    back = _recipe_back(front, back_fill, back_extra)
    rows = {
        "S": _frames(front, "S"),
        "W": _frames(side.transpose(Image.FLIP_LEFT_RIGHT), "W"),
        "E": _frames(side, "E"),
        "N": _frames(back, "N"),
    }
    sheet = Image.new("RGBA", (80, 64), (0, 0, 0, 0))
    for r, d in enumerate(["S", "W", "E", "N"]):
        for c, f in enumerate(["idle", "walkA", "walkB", "pushA", "pushB"]):
            sheet.paste(rows[d][f], (c * 16, r * 16), rows[d][f])
    return sheet


def build_knight():
    return build_hero(KNIGHT_TILE)


def build_wizard():
    # the wizard's hat and robe are purple: from behind the hat covers the face and the beard, in the two purples
    robe = {(192, 203, 220): hexc_rgb("#9b4ca3"), (170, 183, 204): hexc_rgb("#7a3a86"), (139, 155, 180): hexc_rgb("#9b4ca3")}
    purple = (hexc_rgb("#d176d0"), hexc_rgb("#9b4ca3"))
    # the side cover is the hat's purple (not the knight's grey); from behind, the beard and robe are purple too
    return build_hero(84, back_fill=purple, back_extra=(range(6, 16), robe), side_cover=hexc_rgb("#9b4ca3"))


# The red cloak: the pack's second adventurer (tile 85) with its blue-grey shirt recoloured to a red cloak.
CLOAK_MAP = {
    (192, 203, 220): hexc_rgb("#b03434"),
    (170, 183, 204): hexc_rgb("#963030"),
    (139, 155, 180): hexc_rgb("#783028"),
    (118, 59, 54): hexc_rgb("#5c1e24"),
}


# the hood: the pack's hair turns to the same red, so the face sits in a red hood, and the back is all hood and cloak
HOOD_MAP = {
    (189, 108, 74): hexc_rgb("#b03434"),
    (118, 59, 54): hexc_rgb("#7a2428"),
}


def build_cloak():
    # the red hood covers the hair and the back of the head; the face stays open; the back view is hood and cloak
    red = hexc_rgb("#b03434")
    return build_hero(85, back_fill=(red, red), front_map={**CLOAK_MAP, **HOOD_MAP}, side_cover=red)


MAIN = {"knight": build_knight, "wizard": build_wizard, "cloak": build_cloak}

if __name__ == "__main__":
    (ART / "heroes").mkdir(parents=True, exist_ok=True)
    for hid, make in MAIN.items():
        make().save(ART / "heroes" / f"{hid}.png")
        print("wrote heroes/%s.png" % hid)
