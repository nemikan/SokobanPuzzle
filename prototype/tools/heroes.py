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
M = g.MASK
STEEL = g.hexc("#cccce4")
STEEL_M = g.hexc("#8494b4")
STEEL_D = g.hexc("#546c84")
SKIN = g.hexc("#e49c6c")
EYE = g.hexc("#243c24")
DARK = g.hexc("#24243c")
TABARD = g.hexc("#3f5fa8")
BROWN = g.hexc("#6b4a2b")


def _mask():
    return g.Img(16, 16)


def _finish(parts):
    return g.finish_icon(parts)


def _to_pil(img):
    out = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    for y in range(16):
        for x in range(16):
            r, gg, b, a = img.px[y][x]
            if a:
                out.putpixel((x, y), (r, gg, b, a))
    return out


def side_view():
    """Facing east: helm with a visor and an open faceplate at the front, shield on the back, one leg in front."""
    helm, face, eye, visor, neck, body, shield, belt, arm, legs, boots = [_mask() for _ in range(11)]
    helm.fill(4, 1, 8, 5, M); helm.fill(3, 2, 2, 4, M)
    visor.fill(9, 3, 3, 1, M)
    face.fill(9, 4, 3, 3, M)
    eye.set(11, 5, M)
    neck.fill(7, 6, 4, 1, M)
    body.fill(5, 7, 6, 6, M)
    shield.fill(2, 6, 2, 6, M)
    belt.fill(5, 11, 6, 1, M)
    arm.fill(9, 8, 2, 4, M)
    legs.fill(6, 13, 2, 2, M); legs.fill(9, 13, 2, 2, M)
    boots.fill(5, 15, 3, 1, M); boots.fill(9, 15, 3, 1, M)
    return _finish([
        (shield, TABARD), (helm, STEEL), (visor, DARK), (face, SKIN), (eye, EYE), (neck, STEEL_D), (body, STEEL_M),
        (belt, BROWN), (arm, STEEL_M), (legs, STEEL_D), (boots, DARK),
    ])


def back_view():
    """Facing south (away): the helm from behind with no face, the tabard down the back, the shield on the arm."""
    helm, body, tabard, shoulders, arms, legs, boots = [_mask() for _ in range(7)]
    helm.fill(4, 1, 8, 6, M); helm.set(4, 1, (0, 0, 0, 0)); helm.set(11, 1, (0, 0, 0, 0))
    shoulders.fill(2, 7, 12, 2, M)
    body.fill(4, 7, 8, 6, M)
    tabard.fill(7, 8, 2, 6, M)
    arms.fill(2, 9, 2, 4, M); arms.fill(12, 9, 2, 4, M)
    legs.fill(5, 13, 2, 2, M); legs.fill(9, 13, 2, 2, M)
    boots.fill(5, 15, 2, 1, M); boots.fill(9, 15, 2, 1, M)
    return _finish([
        (helm, STEEL), (shoulders, STEEL), (body, STEEL_M), (arms, STEEL_M), (tabard, TABARD), (legs, STEEL_D), (boots, DARK),
    ])


def _front():
    tiles = Image.open(PACK).convert("RGBA")
    x, y = KNIGHT_TILE % 12, KNIGHT_TILE // 12
    return tiles.crop((x * 17, y * 17, x * 17 + 16, y * 17 + 16))


def _shift(img, dx, dy):
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.paste(img, (dx, dy), img)
    return out


def _strides(base):
    """Idle, walk A and B (the legs step, the body bobs), push A and B (the body leans into the push)."""
    legs = base.crop((0, 12, 16, 16))
    no_legs = base.copy()
    no_legs.paste((0, 0, 0, 0), (0, 12, 16, 16))
    left = legs.crop((0, 0, 8, 4))
    right = legs.crop((8, 0, 16, 4))
    walk_a = no_legs.copy()
    walk_a.paste(left, (-1, 12), left)
    walk_a.paste(right, (1, 12), right)
    walk_b = no_legs.copy()
    walk_b.paste(left, (1, 12), left)
    walk_b.paste(right, (-1, 12), right)
    return {
        "idle": base,
        "walkA": _shift(walk_a, 0, -1),
        "walkB": _shift(walk_b, 0, -1),
        "pushA": _shift(base, 1, 0),
        "pushB": _shift(base, 1, -1),
    }


def build_knight():
    side = _to_pil(side_view())
    back = _to_pil(back_view())
    rows = {
        "S": _strides(_front()),
        "W": _strides(side.transpose(Image.FLIP_LEFT_RIGHT)),
        "E": _strides(side),
        "N": _strides(back),
    }
    rows["W"]["pushA"] = _shift(rows["W"]["idle"], -1, 0)
    rows["W"]["pushB"] = _shift(rows["W"]["idle"], -1, -1)
    sheet = Image.new("RGBA", (80, 64), (0, 0, 0, 0))
    for r, d in enumerate(["S", "W", "E", "N"]):
        for c, f in enumerate(["idle", "walkA", "walkB", "pushA", "pushB"]):
            sheet.paste(rows[d][f], (c * 16, r * 16), rows[d][f])
    return sheet


MAIN = {"knight": build_knight}

if __name__ == "__main__":
    (ART / "heroes").mkdir(parents=True, exist_ok=True)
    for hid, make in MAIN.items():
        make().save(ART / "heroes" / f"{hid}.png")
        print("wrote heroes/%s.png" % hid)
