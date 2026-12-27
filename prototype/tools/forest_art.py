"""Art for the outdoor areas. The Quarry (qu_) and Frost Hollow (fr_) are at the end; the rest is the forest: ground, trees, river plants, brambles, cliffs, felled trunks and small animals.

Drawn with gen_art's pixel tools. Writes art/tiles/fo_*.png and adds the names to art/assets.json. Tall things are more than
16 pixels high and stand on the bottom of their cell. Run from the project root:  python prototype/tools/forest_art.py
"""
import json
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_art import ASSETS, OUT, Img, hexc, mix  # noqa: E402

DARK = hexc("#14241c")
GRASS = [hexc("#5d9849")] * 6  # one green, so the ground shows no grid; wild.gd lays soft patches over it
BLADE, BLADE_D = hexc("#86bf5c"), hexc("#457a39")
LEAF = [hexc("#1d4a30"), hexc("#2b6a3b"), hexc("#3f8a45"), hexc("#69ad53")]
PINE = [hexc("#1c4a45"), hexc("#28695a"), hexc("#3f8f70"), hexc("#7cc091")]
BARK_D, BARK, BARK_L = hexc("#4a2f1e"), hexc("#7a5030"), hexc("#a97a4a")
STONE_D, STONE, STONE_L = hexc("#4c5450"), hexc("#78827a"), hexc("#a9b3a2")
THORN_D, THORN, THORN_L = hexc("#4b2f28"), hexc("#83553a"), hexc("#b98755")


def ground(v):
    t, base, rng = Img(16, 16), GRASS[v], random.Random(v)
    t.fill(0, 0, 16, 16, base)
    for _ in range(9):
        x, y = rng.randrange(16), rng.randrange(1, 16)
        t.set(x, y, mix(base, BLADE_D, 0.45))
        t.set(x, y - 1, mix(base, BLADE, 0.5))
    return t


def tuft():
    t = Img(16, 16)
    for x, h in ((2, 5), (4, 8), (6, 6), (8, 10), (10, 7), (12, 9), (14, 5)):
        for k in range(h):
            t.set(x + (1 if k > h - 3 and x % 4 else 0), 15 - k, mix(BLADE_D, BLADE, k / h))
    return t


def flower(petal, heart):
    t = Img(16, 16)
    for x, y in ((4, 6), (11, 9)):
        t.fill(x, y + 2, 1, 4, BLADE_D)
        for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            t.set(x + a, y + b, petal)
        t.set(x, y, heart)
    return t


def mushrooms():
    t = Img(16, 16)
    for x, y, r in ((5, 9, 3), (11, 11, 2)):
        t.fill(x - 1, y, 2, 4, hexc("#e9dcc0"))
        for k in range(r):
            t.fill(x - r + k, y - k, 2 * (r - k), 1, hexc("#c4473a"))
        t.set(x - 1, y - 1, hexc("#fff3dd"))
    t.outline(DARK)
    return t


def blob(t, cx, cy, r, pal, rng):
    t.circle(cx, cy, r, pal[1])
    t.circle(cx - 1, cy - 1, max(1, r - 2), pal[2])
    for _ in range(r * 3):
        a, b = rng.randint(-r, r), rng.randint(-r, r)
        if a * a + b * b < r * r - 1:
            t.set(cx + a, cy + b, pal[3] if a + b < -1 else pal[0] if a + b > 2 else pal[2])


def dense(v):
    """An old broad tree of the deep wood: wide enough to join up with its neighbours."""
    t, rng = Img(24, 23), random.Random(40 + v)
    t.fill(10, 17, 4, 6, BARK_D)
    t.fill(11, 17, 1, 6, BARK)
    for cx, cy, r in (((6, 13, 5), (17, 13, 5), (12, 13, 6), (8, 8, 5), (15, 8, 5), (12, 6, 5)), ((6, 12, 5), (18, 14, 4), (12, 13, 6), (11, 7, 6), (17, 8, 4)),
                      ((7, 13, 5), (16, 12, 6), (9, 7, 6), (15, 6, 5)))[v]:
        blob(t, cx, cy, r, LEAF, rng)
    t.outline(DARK)
    return t


def bush(v):
    """The low front of the wood, where it meets open ground to the north: it hides nothing behind it."""
    t, rng = Img(22, 18), random.Random(90 + v)
    for cx, cy, r in (((5, 11, 4), (16, 11, 4), (11, 9, 6), (11, 13, 4)), ((6, 10, 5), (16, 12, 4), (12, 11, 5)))[v]:
        blob(t, cx, cy, r, LEAF, rng)
    t.outline(DARK)
    return t


def tree():
    """A slim pine with a bare trunk: the kind an axe can fell. A different green and shape from the deep wood."""
    t = Img(16, 26)
    t.fill(7, 17, 3, 9, BARK)
    t.fill(7, 17, 1, 9, BARK_L)
    t.fill(9, 17, 1, 9, BARK_D)
    for top, half in ((1, 4), (6, 5), (11, 7)):
        for k in range(8):
            w = max(1, half * (k + 1) // 8)
            t.fill(8 - w, top + k, 2 * w, 1, PINE[1])
            t.set(8 - w, top + k, PINE[2])
            t.fill(8 - w + 1, top + k, max(1, w // 2), 1, PINE[2])
            t.set(8 + w - 1, top + k, PINE[0])
        t.fill(8 - half + 1, top + 7, 2 * half - 2, 1, PINE[0])
        t.set(7, top + 2, PINE[3])
    t.outline(DARK)
    return t


def stump():
    t = Img(16, 16)
    t.fill(4, 7, 8, 6, BARK)
    t.fill(4, 11, 8, 2, BARK_D)
    t.fill(3, 12, 10, 1, BARK_D)
    t.fill(4, 5, 8, 4, hexc("#d9b27a"))
    t.fill(6, 6, 4, 2, hexc("#b98a55"))
    t.outline(DARK)
    return t


def trunk(vertical):
    t = Img(16, 16)
    for a in range(16):
        for b, c in enumerate((BARK_L, BARK_L, BARK, BARK, BARK, BARK, BARK_D, BARK_D)):
            x, y = (4 + b, a) if vertical else (a, 4 + b)
            t.set(x, y, c)
        for b in (3, 12):
            t.set(*((b, a) if vertical else (a, b)), DARK)
    for a, b in ((3, 6), (9, 8), (13, 5)):
        for k in range(3):
            t.set(*((b, a + k) if vertical else (a + k, b)), BARK_D)
    return t


def bramble(v):
    """A tangle of thorns: a dark thicket that joins up with its neighbours, with pale canes looping through it every way."""
    t, rng = Img(20, 19), random.Random(170 + v)
    for cx, cy, r in ((5, 13, 5), (14, 13, 5), (10, 10, 6), (10, 14, 5)):
        t.circle(cx, cy, r, hexc("#3c2a26"))
    for _ in range(9):
        x, y = rng.randint(2, 17), rng.randint(6, 17)
        dx, dy = rng.choice((-1, 1)), -1
        for k in range(rng.randint(6, 11)):
            c = (THORN_L, THORN, THORN)[k % 3]
            t.set(x, y, c)
            if k % 3 == 2:
                t.set(x + dx, y + 1, hexc("#d8b98a"))
            x += dx
            if k % 2 == 0:
                y += dy
            if k > 4:
                dy = 1
    for _ in range(4):
        x, y = rng.randint(3, 15), rng.randint(6, 15)
        t.fill(x, y, 2, 1, hexc("#8f8d45"))
        t.set(x, y - 1, hexc("#b9b65e"))
    t.outline(DARK)
    return t


def ash():
    t = ground(1)
    rng = random.Random(3)
    for _ in range(60):
        t.set(rng.randrange(16), rng.randrange(16), rng.choice((hexc("#4a4a3c"), hexc("#5d6047"), hexc("#3b3a33"), hexc("#8b8a78"))))
    return t


def cliff():
    t, rng = Img(16, 16), random.Random(8)
    t.fill(0, 0, 16, 16, STONE)
    t.fill(0, 0, 16, 2, GRASS[0])
    t.fill(0, 2, 16, 1, BLADE_D)
    for x in (0, 5, 11):
        t.fill(x, 3, 1, 13, STONE_D)
        t.fill(x + 1, 3, 1, 12, STONE_L)
    for _ in range(9):
        x, y = rng.randrange(15), rng.randrange(5, 15)
        t.fill(x, y, 2, 1, STONE_D)
    t.fill(0, 14, 16, 2, STONE_D)
    return t


def ladder():
    t = Img(16, 16)
    for x in (4, 11):
        t.fill(x, 0, 1, 16, hexc("#d6b86b"))
    for y in (1, 5, 9, 13):
        t.fill(4, y, 8, 2, BARK_L)
        t.fill(4, y + 1, 8, 1, BARK_D)
    return t


def post():
    t = Img(16, 22)
    t.fill(6, 5, 4, 17, BARK)
    t.fill(6, 5, 1, 17, BARK_L)
    t.fill(9, 5, 1, 17, BARK_D)
    t.fill(5, 3, 6, 3, hexc("#8f98a4"))
    t.ring(8, 9, 2, hexc("#c3ccd6"))
    t.outline(DARK)
    return t


def paving():
    t = ground(0)
    for x, y, w, h in ((1, 1, 7, 6), (9, 0, 6, 7), (0, 8, 6, 7), (7, 8, 8, 7)):
        t.fill(x, y, w, h, hexc("#a39c86"))
        t.fill(x, y, w, 1, hexc("#c2bba3"))
        t.fill(x, y + h - 1, w, 1, hexc("#7f7966"))
    return t


def lily():
    t = Img(16, 16)
    t.circle(6, 8, 3, hexc("#4f9a55"))
    t.fill(6, 8, 4, 1, (0, 0, 0, 0))
    t.circle(12, 12, 2, hexc("#3f8a4a"))
    t.set(5, 6, hexc("#f3c6d8"))
    t.set(6, 6, hexc("#ffe9f1"))
    return t


def reeds():
    t = Img(16, 18)
    for x, h in ((3, 12), (6, 16), (10, 14), (13, 10)):
        t.fill(x, 18 - h, 1, h, hexc("#33602f"))
        t.fill(x, 18 - h, 2, 4, hexc("#6b4326"))
    return t


def bird(flap):
    t = Img(10, 8)
    body, wing = hexc("#d9674a"), hexc("#8a3a34")
    t.fill(3, 3, 5, 3, body)
    t.fill(7, 2, 2, 2, body)
    t.set(9, 3, hexc("#f0c866"))
    t.set(8, 2, DARK)
    t.fill(1, 4, 2, 1, wing)
    t.fill(3, 0 if flap else 4, 3, 3 if flap else 2, wing)
    if not flap:
        t.set(5, 6, DARK)
        t.set(5, 7, DARK)
    return t


def leaf_flame(f):
    t = Img(16, 18)
    for x, h in ((3, (9, 13, 10)[f]), (8, (15, 12, 16)[f]), (12, (10, 14, 8)[f])):
        for k in range(h):
            w = max(1, (h - k) // 4 + 1)
            c = hexc("#ffe58a") if k < h * 0.3 else hexc("#f7a531") if k < h * 0.65 else hexc("#e2572b")
            t.fill(x - w // 2 + ((k + f) % 3 == 0), 17 - k, w, 1, c)
    return t


def speckled(base, dark, light, seed, n=12):
    t, rng = Img(16, 16), random.Random(seed)
    t.fill(0, 0, 16, 16, hexc(base))
    for _ in range(n):
        x, y = rng.randrange(15), rng.randrange(1, 16)
        t.set(x, y, hexc(dark))
        t.set(x + 1, y - 1, hexc(light))
    return t


def crag(v, w, h, pal, snow=False):
    """A block of rock: a lit top, a shaded foot, a few cracks. With snow it wears a white cap."""
    t, rng = Img(w, h), random.Random(300 + v)
    d, m, l = (hexc(c) for c in pal)
    top = 2 + v % 3
    t.poly([(2, h - 1), (1, h // 2), (4, top + 2), (w // 2 - 2 + v, top - 1), (w - 5, top + 1 + v % 2), (w - 2, h // 2 + 1), (w - 2, h - 1)], m)
    t.poly([(4, top + 2), (w // 2 - 2 + v, top), (w - 6, top + 2), (w - 9, h // 2), (6, h // 2 + 1)], l)
    t.fill(2, h - 3, w - 4, 3, d)
    for _ in range(3):
        x, y = rng.randint(4, w - 7), rng.randint(h // 2, h - 5)
        t.line(x, y, x + rng.randint(1, 3), y + 3, d)
    if snow:
        t.poly([(3, top + 3), (w // 2 - 2 + v, top - 1), (w - 4, top + 2), (w - 6, top + 5), (w // 2, top + 4), (6, top + 6)], hexc("#f4fafc"))
    t.outline(hexc("#1c1a20"))
    return t


def boulder(turn):
    t = Img(16, 16)
    t.circle(8, 8, 6, hexc("#8d7a68"))
    t.circle(7, 6, 4, hexc("#b09c86"))
    for x, y in (((5, 5), (10, 9), (7, 12)), ((9, 4), (5, 9), (11, 11)))[turn]:
        t.fill(x, y, 2, 1, hexc("#5e4f44"))
        t.set(x + 1, y + 1, hexc("#5e4f44"))
    t.outline(hexc("#1c1a20"))
    return t


def snow_pine(v):
    t = Img(20, 25)
    t.fill(9, 20, 3, 5, BARK_D)
    for top, half in ((1, 4), (6, 7), (12, 9)):
        for k in range(8):
            w = max(1, half * (k + 1) // 8)
            t.fill(10 - w, top + k, 2 * w, 1, hexc("#2f5a68"))
            t.fill(10 - w, top + k, max(1, w - (k + v) % 3), 1, hexc("#eef6fa") if k < 4 else hexc("#4b7f8c"))
    t.outline(hexc("#14202a"))
    return t


def glare():
    t = Img(16, 16)
    t.fill(0, 0, 16, 16, hexc("#a9d8ea"))
    for x, y, n in ((2, 5, 5), (9, 11, 5), (10, 3, 3), (4, 13, 3)):
        for k in range(n):
            t.set(x + k, y - k, hexc("#e3f6fc"))
    t.set(6, 9, hexc("#86bfd6"))
    t.set(13, 7, hexc("#86bfd6"))
    return t


def ore():
    t = Img(16, 16)
    for x, y, c in ((4, 10, "#c9a13f"), (9, 12, "#c9a13f"), (11, 7, "#8b9bb5")):
        t.fill(x, y, 3, 2, hexc("#6d6258"))
        t.set(x + 1, y, hexc(c))
    return t


def lava(f):
    t = Img(16, 16)
    t.fill(0, 0, 16, 16, hexc("#d9481c"))
    for y, x0, n in ((2, 1, 6), (6, 9, 5), (9, 3, 7), (13, 10, 6)):
        for k in range(n):
            x = (x0 + k + f * (3 if y % 2 else 2)) % 16
            t.set(x, y, hexc("#ffb03a"))
            t.set(x, (y + 1) % 16, hexc("#f47b25"))
    for x, y in ((5, 4), (13, 11), (1, 14)):
        t.set((x + f) % 16, y, hexc("#ffe58a"))
    return t


def crust():
    """A thin dark plate on the fire: bright seams show through, so it reads as something that will not last."""
    t = Img(16, 16)
    t.fill(0, 0, 16, 16, hexc("#e2632a"))
    t.fill(1, 1, 14, 14, hexc("#4d3a3c"))
    t.fill(1, 1, 14, 1, hexc("#6b5250"))
    t.fill(1, 13, 14, 2, hexc("#35272b"))
    for a, b in (((4, 1), (7, 7)), ((7, 7), (13, 9)), ((7, 7), (5, 14))):
        t.line(*a, *b, hexc("#c9502a"))
    return t


def brazier(lit):
    t = Img(16, 16)
    t.fill(1, 1, 14, 14, hexc("#5b4a50"))
    t.fill(2, 2, 12, 11, hexc("#776369"))
    t.circle(8, 8, 4, hexc("#2b2227"))
    t.circle(8, 8, 3, hexc("#f7a531") if lit else hexc("#4a3c40"))
    if lit:
        t.circle(8, 7, 1, hexc("#ffe58a"))
    return t


def main():
    made = {f"fo_floor{v}": ground(v) for v in range(6)}
    made |= {f"fo_dense{v}": dense(v) for v in range(3)}
    made |= {f"fo_bush{v}": bush(v) for v in range(2)}
    made |= {f"fo_bramble{v}": bramble(v) for v in range(4)}
    made |= {f"fo_fire{v}": leaf_flame(v) for v in range(3)}
    made |= {"fo_tuft": tuft(), "fo_flower0": flower(hexc("#f4f0e6"), hexc("#f0c04a")), "fo_flower1": flower(hexc("#b58be0"), hexc("#f6e08a")),
             "fo_mushroom": mushrooms(), "fo_tree": tree(), "fo_stump": stump(), "fo_trunk_h": trunk(False), "fo_trunk_v": trunk(True), "fo_ash": ash(),
             "fo_paving": paving(), "fo_cliff": cliff(), "fo_ladder": ladder(), "fo_post": post(), "fo_lily": lily(), "fo_reeds": reeds(), "fo_bird0": bird(False), "fo_bird1": bird(True)}
    made |= {"qu_floor": speckled("#b89468", "#9a7850", "#cdaa7c", 1), "qu_boulder0": boulder(0), "qu_boulder1": boulder(1), "qu_ore": ore(),
             "fr_floor": speckled("#e4eef3", "#c8dae4", "#ffffff", 2, 9), "fr_ice": glare()}
    made |= {f"em_lava{f}": lava(f) for f in range(4)}
    made |= {"em_floor": speckled("#54464c", "#40343a", "#6b5b60", 5), "em_crust": crust(), "em_brazier0": brazier(False), "em_brazier1": brazier(True)}
    for v in range(3):
        made[f"em_dense{v}"] = crag(v, 20, 23, ("#2a2028", "#4a3a44", "#6a5560"))
        made[f"em_bush{v % 2}"] = crag(v, 19, 17, ("#2a2028", "#4a3a44", "#6a5560"))
    for v in range(3):
        made[f"qu_dense{v}"] = crag(v, 20, 23, ("#54403a", "#8a6650", "#b98d66"))
        made[f"fr_dense{v}"] = snow_pine(v)
    for v in range(2):
        made[f"qu_bush{v}"] = crag(v, 19, 17, ("#54403a", "#8a6650", "#b98d66"))
        made[f"fr_bush{v}"] = crag(v, 19, 17, ("#51657a", "#7f9ab0", "#a9c2d2"), True)
    assets = json.loads(ASSETS.read_text(encoding="utf-8"))
    for name, img in made.items():
        img.to_png(OUT / "tiles" / f"{name}.png")
        assets["tiles"][name] = f"tiles/{name}.png"
    ASSETS.write_text(json.dumps(assets, indent=1), encoding="utf-8", newline="\n")
    print(f"wrote {len(made)} images")


if __name__ == "__main__":
    main()
