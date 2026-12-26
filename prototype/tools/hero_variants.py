"""Three front-view hero options for comparison (not used by the game until one is chosen).

Each figure is built from masks in the same way as the item icons: one base colour per material, shaded
light-top-left and shadowed bottom-right, with a dark outline. Writes three 16x16 PNGs to the folder given.
Run from the project root:  python prototype/tools/hero_variants.py <folder>
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_art as g  # noqa: E402

M = g.MASK


def mask():
    return g.Img(16, 16)


def cloak_adventurer():
    hood, face, eyes, tunic, belt, boots, gloves, bedroll = [mask() for _ in range(8)]
    hood.fill(4, 1, 8, 4, M); hood.set(4, 1, (0, 0, 0, 0)); hood.set(11, 1, (0, 0, 0, 0))
    hood.fill(3, 5, 10, 2, M)
    hood.fill(3, 7, 10, 6, M); hood.fill(2, 9, 12, 4, M)
    face.fill(5, 4, 6, 4, M)
    eyes.set(6, 5, M); eyes.set(9, 5, M)  # two dark eye pixels, spaced apart
    tunic.fill(6, 7, 4, 6, M)
    belt.fill(5, 10, 6, 1, M)
    boots.fill(5, 13, 2, 2, M); boots.fill(9, 13, 2, 2, M)
    gloves.fill(2, 10, 2, 2, M); gloves.fill(12, 10, 2, 2, M)
    bedroll.fill(3, 12, 10, 1, M)  # a strap of the pack below the belt; the bedroll shows from behind
    return g.finish_icon([
        (hood, hexc("#a83232")), (bedroll, hexc("#c9b27a")), (face, hexc("#f0c078")), (eyes, hexc("#18182e")),
        (tunic, hexc("#7b5030")), (belt, hexc("#3a2418")), (boots, hexc("#3a2418")), (gloves, hexc("#4f301a")),
    ])


def hexc(h):
    return g.hexc(h)


def knight():
    helm, visor, plume, body, tabard, trim, arms, legs = [mask() for _ in range(8)]
    helm.fill(4, 1, 8, 6, M); helm.set(4, 1, (0, 0, 0, 0)); helm.set(11, 1, (0, 0, 0, 0))
    visor.fill(5, 4, 6, 1, M)
    plume.fill(7, 0, 2, 2, M)
    body.fill(2, 7, 12, 2, M); body.fill(4, 7, 8, 6, M)
    tabard.fill(6, 8, 4, 6, M)
    trim.fill(6, 8, 1, 6, M); trim.fill(9, 8, 1, 6, M)
    arms.fill(2, 9, 2, 4, M); arms.fill(12, 9, 2, 4, M)
    legs.fill(5, 13, 2, 2, M); legs.fill(9, 13, 2, 2, M)
    return g.finish_icon([
        (helm, hexc("#9aa3b5")), (plume, hexc("#b8402c")), (visor, hexc("#18182e")), (body, hexc("#8c96a8")),
        (arms, hexc("#8c96a8")), (legs, hexc("#6c7588")), (tabard, hexc("#3f5fa8")), (trim, hexc("#e0b040")),
    ])


def tinkerer():
    cap, face, beard, eyes, jerkin, apron, sleeves, belt, trousers = [mask() for _ in range(9)]
    cap.fill(3, 1, 10, 3, M)
    face.fill(5, 4, 6, 4, M)
    eyes.set(6, 5, M); eyes.set(9, 5, M)
    beard.fill(5, 7, 6, 3, M)
    jerkin.fill(4, 9, 8, 5, M)
    apron.fill(5, 10, 6, 5, M)
    sleeves.fill(2, 10, 2, 3, M); sleeves.fill(12, 10, 2, 3, M)
    belt.fill(4, 12, 8, 1, M)
    trousers.fill(5, 14, 2, 2, M); trousers.fill(9, 14, 2, 2, M)
    return g.finish_icon([
        (cap, hexc("#6b4a2b")), (face, hexc("#f0c078")), (eyes, hexc("#18182e")), (beard, hexc("#9b8b7a")),
        (jerkin, hexc("#9a4f2a")), (sleeves, hexc("#9a4f2a")), (apron, hexc("#8a5a32")), (belt, hexc("#3a2418")),
        (trousers, hexc("#3a3346")),
    ])


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    for name, make in [("cloak", cloak_adventurer), ("knight", knight), ("tinkerer", tinkerer)]:
        make().to_png(out / f"hero_{name}.png")
    print("wrote 3 variants to", out)
