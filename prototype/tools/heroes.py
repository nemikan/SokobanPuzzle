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


def side_view():
    """Facing east, drawn to the front view's proportions: barred helm, open faceplate with one eye, tabard, belt, legs."""
    helm, bars, face, eye, body, tabard, belt, legs, boots, shield = [_mask() for _ in range(10)]
    helm.fill(4, 1, 8, 6, M); helm.fill(3, 2, 1, 4, M)
    bars.fill(6, 2, 1, 4, M); bars.fill(8, 2, 1, 4, M); bars.fill(10, 2, 1, 4, M)
    face.fill(9, 4, 3, 3, M)
    eye.set(11, 5, M)
    body.fill(4, 7, 8, 5, M)
    tabard.fill(6, 8, 4, 4, M)
    belt.fill(4, 11, 8, 1, M)
    legs.fill(5, 12, 2, 3, M); legs.fill(9, 12, 2, 3, M)
    boots.fill(5, 15, 2, 1, M); boots.fill(9, 15, 2, 1, M)
    shield.fill(2, 7, 2, 5, M)
    return _finish([
        (shield, TABARD), (helm, HELM_L), (bars, BAR), (face, SKIN), (eye, EYE), (body, HELM_M),
        (tabard, TABARD), (belt, BELT), (legs, HELM_D), (boots, OUTLINE),
    ])


def back_view():
    """Facing away: the helm from behind with no face, the shoulders, the tabard down the back, the legs."""
    helm, shoulders, body, tabard, legs, boots = [_mask() for _ in range(6)]
    helm.fill(4, 1, 8, 6, M)
    shoulders.fill(2, 7, 12, 2, M)
    body.fill(4, 9, 8, 3, M)
    tabard.fill(7, 9, 2, 3, M)
    legs.fill(5, 12, 2, 3, M); legs.fill(9, 12, 2, 3, M)
    boots.fill(5, 15, 2, 1, M); boots.fill(9, 15, 2, 1, M)
    return _finish([
        (helm, HELM_L), (shoulders, HELM_M), (body, HELM_M), (tabard, TABARD), (legs, HELM_D), (boots, OUTLINE),
    ])


def _front():
    tiles = Image.open(PACK).convert("RGBA")
    x, y = KNIGHT_TILE % 12, KNIGHT_TILE // 12
    return tiles.crop((x * 17, y * 17, x * 17 + 16, y * 17 + 16))


def _bob(img):
    """Moves the upper body up one pixel. Row 0 is empty in every view, so nothing is lost; the legs stay put."""
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.paste(img.crop((0, 1, 16, 12)), (0, 0), img.crop((0, 1, 16, 12)))  # rows 1..11 move to 0..10
    out.paste(img.crop((0, 12, 16, 16)), (0, 12), img.crop((0, 12, 16, 16)))  # legs unchanged
    return out


def _frames(base):
    """idle, walk A (body up 1 px), walk B (body up 1 px as well: no leg change is drawn yet), push A and B.

    Push frames are not drawn yet for the front and back views; they use the same bob as the walk.
    """
    b = _bob(base)
    return {"idle": base, "walkA": b, "walkB": base, "pushA": b, "pushB": base}


def build_knight():
    side = _to_pil(side_view())
    back = _to_pil(back_view())
    rows = {
        "S": _frames(_front()),
        "W": _frames(side.transpose(Image.FLIP_LEFT_RIGHT)),
        "E": _frames(side),
        "N": _frames(back),
    }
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
