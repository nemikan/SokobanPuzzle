"""Gale Rune rule in crate_solver.py: a gust moves the first wooden crate or log two or more cells away.

Run from the project root:  python prototype/tools/test_gale.py
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from crate_solver import COLS, Layout, start_state, step  # noqa: E402


def check(name, cond, detail=""):
    print(("ok   " if cond else "FAIL ") + name + (f" ({detail})" if detail and not cond else ""))
    return cond


def room(row4, gale=1, glue=0):
    rows = ["################"] * 9
    rows = [r for r in rows]
    base = ["################", "#..............#", "#..............#", "#..............#", "#..............#",
            "#..............#", "#..............#", "#..............#", "################"]
    base[4] = row4
    return {"spawn": [1, 4], "rows": base, "gale": gale, "glue": glue}


def cell(state):
    return (state[0] % COLS, state[0] // COLS)


def main():
    results = []
    # 1. no gale charge: the gust is refused
    lay = Layout(room("#..b..........#", gale=0))
    results.append(check("no gust charge: the gust is refused", step(lay, start_state(lay), "R") is None))

    # 2. the gust moves a crate two cells away one cell further, and the player stays put
    lay = Layout(room("#..b..........#", gale=1))
    res = step(lay, start_state(lay), "R")
    results.append(check("a crate two cells away moves one cell away from the player", res is not None
                         and (4 * COLS + 4) in [i for i in range(COLS * 9) if (res[0][1] >> i) & 1]))
    if res is not None:
        results.append(check("the player does not move and the charge is spent", cell(res[0]) == (1, 4) and res[0][8] == 0))

    # 3. a crate right next to the player is not moved by the gust
    lay = Layout(room("#bb.............#"[:16], gale=1))
    results.append(check("a crate next to the player is not moved by a gust", step(lay, start_state(lay), "R") is None))

    # 4. a wall stops the gust
    lay = Layout(room("#.#..b..........#"[:16], gale=1))
    results.append(check("a wall stops the gust before any crate", step(lay, start_state(lay), "R") is None))

    # 5. a boulder stops the gust
    lay = Layout(room("#.o..b.........#"[:16], gale=1))
    results.append(check("a boulder stops the gust", step(lay, start_state(lay), "R") is None))

    # 6. a fused crate is too heavy: the gust stops at it
    lay = Layout(room("#.bb............#"[:16], gale=1, glue=1))
    s = step(lay, start_state(lay), "e")  # fuse the two crates in front of the player
    results.append(check("glue fuses the pair for the gust test", s is not None))
    if s is not None:
        results.append(check("a fused crate stops the gust", step(lay, s[0], "R") is None))

    # 7. a crate pushed by the gust into a pit fills it
    lay = Layout(room("#..bh.........#"[:16], gale=1))
    res = step(lay, start_state(lay), "R")
    results.append(check("a gust into a pit fills it", res is not None and "fill" in res[1]))

    # 8. a crate pushed by the gust into a deep gap is lost
    lay = Layout(room("#..bD.........#"[:16], gale=1))
    res = step(lay, start_state(lay), "R")
    results.append(check("a gust into a deep gap loses the crate", res is not None and "fall" in res[1]))

    # 9. a log two cells away moves one cell
    lay = Layout(room("#..L..........##"[:16], gale=1))
    res = step(lay, start_state(lay), "R")
    results.append(check("a log two cells away moves one cell", res is not None and (res[0][2] >> (4 * COLS + 4)) & 1 == 1))

    # 10. two charges: a second gust moves the same crate again, and a third is refused
    lay = Layout(room("#..b..........#", gale=2))
    s1 = step(lay, start_state(lay), "R")
    s2 = step(lay, s1[0], "R") if s1 else None
    results.append(check("two charges let the same crate go two cells", s2 is not None and s2[0][8] == 0))
    if s2 is not None:
        results.append(check("a third gust is refused with no charges left", step(lay, s2[0], "R") is None))

    # 11. a gust that moves nothing costs no charge (the refused gust returns no state at all)
    lay = Layout(room("#...............#"[:16], gale=1))
    results.append(check("a gust that moves nothing is refused and costs nothing", step(lay, start_state(lay), "R") is None))

    print(f"{sum(results)}/{len(results)} checks passed")
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())
