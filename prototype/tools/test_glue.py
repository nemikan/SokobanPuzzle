"""Tests for fused crates (Glue Pot) and deep gaps in crate_solver.py.

Run from the project root:  python prototype/tools/test_glue.py
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from crate_solver import COLS, Layout, solve, start_state, step, state_cells  # noqa: E402


def check(name, cond, detail=""):
    print(("ok   " if cond else "FAIL ") + name + (f" ({detail})" if detail and not cond else ""))
    return cond


def room(rows, spawn, glue=0):
    rows = list(rows)
    while len(rows) < 9:
        rows.append("#" * 16)
    return {"spawn": spawn, "rows": rows, "glue": glue}


def run(room_, path):
    lay = Layout(room_)
    s = start_state(lay)
    for m in path:
        res = step(lay, s, m)
        if res is None:
            return s, lay, False
        s = res[0]
    return s, lay, True


def cells(state):
    return state_cells(state)


def main():
    results = []
    base = ["################",
            "#..............#",
            "#..............#",
            "#..............#",
            "#..............#",
            "#..............#",
            "#..............#",
            "#..............#",
            "################"]

    def with_row(row_y, text):
        rows = list(base)
        rows[row_y] = text
        return rows

    # 1. glue needs a charge: with none, the action is refused
    r0 = room(with_row(3, "#.bb...........#"), (1, 3), glue=0)
    lay = Layout(r0)
    results.append(check("no glue charge: the glue action is refused", step(lay, start_state(lay), "e") is None))

    # 2. glue fuses the crate in front with the crate behind it, and the player stays put
    r1 = room(with_row(3, "#.bb...........#"), (1, 3), glue=1)
    lay = Layout(r1)
    res = step(lay, start_state(lay), "e")
    results.append(check("glue fuses the two crates in front of the player", res is not None and len(res[0][5]) == 1))
    if res is not None:
        results.append(check("the player does not move when gluing", res[0][0] == 3 * COLS + 1))
        results.append(check("glue uses its charge", res[0][7] == 0))

    # 3. a fused crate moves as one: a push takes both cells one step
    r2 = room(with_row(3, "#.bb...........#"), (1, 3), glue=1)
    lay2 = Layout(r2)
    g2 = step(lay2, start_state(lay2), "e")[0]
    res2 = step(lay2, g2, "E")
    fused_after = res2[0][5] if res2 is not None else ()
    results.append(check("a fused crate moves as one piece when pushed",
                         res2 is not None and len(fused_after) == 1 and fused_after[0] == (3 * COLS + 3, 0),
                         "fused %s" % (fused_after,)))

    # 4. a sideways push that one cell cannot make does not move the fused crate
    rows = with_row(3, "#.bb...........#")
    rows[2] = "#..#............#"  # a wall above (3,2) blocks the north cell of the fused crate
    r4 = room(rows, (2, 4), glue=1)
    lay4 = Layout(r4)
    s4 = start_state(lay4)
    g4 = step(lay4, s4, "n")  # the crate in front of (2,4) is at (2,3); behind it (2,2) is a wall: no fuse
    results.append(check("no fuse into a wall", g4 is None))

    # 5. deep gap: a single crate pushed into it is lost, and the gap stays
    rows = with_row(3, "#..bD..........#")
    r5 = room(rows, (2, 3))
    lay5 = Layout(r5)
    res5 = step(lay5, start_state(lay5), "E")
    results.append(check("a single crate pushed into a deep gap is lost", res5 is not None and res5[1] == ("push", "fall")
                         and res5[0][1] == 0))
    if res5 is not None:
        results.append(check("the deep gap stays a gap after the crate is lost", (lay5.m_deep >> (3 * COLS + 4)) & 1 == 1))

    # 6. a fused crate across two deep cells wedges and becomes a walkable bridge
    rows = with_row(3, "#.bbDD.........#")
    r6 = room(rows, (1, 3), glue=1)
    lay6 = Layout(r6)
    s6 = start_state(lay6)
    g6 = step(lay6, s6, "e")
    s6 = g6[0]
    # the fused crate is at (2,3)-(3,3); push it east twice so it sits over the deep cells (4,3),(5,3)
    res6 = step(lay6, s6, "E")  # cells (3,3),(4,3): one cell over the deep gap, it stays up
    res6 = step(lay6, res6[0], "E") if res6 else None  # cells (4,3),(5,3): both over the deep gap, it wedges
    results.append(check("a fused crate over two deep cells becomes a bridge", res6 is not None and "bridge" in res6[1]))
    if res6 is not None:
        results.append(check("the bridge cells are gone from the deep gap", res6[0][6] == 0 and res6[0][1] == 0))

    # 7. a fused crate with one cell over a pit stays up and keeps moving
    rows = with_row(3, "#.bb.h...........#")
    r7 = room(rows, (1, 3), glue=1)
    lay7 = Layout(r7)
    s7 = step(lay7, start_state(lay7), "e")[0]
    res7 = step(lay7, s7, "E")  # cells (3,3),(4,3): one cell over the pit at (4,3)? the pit is at (5,3)
    res7 = step(lay7, res7[0], "E") if res7 else None  # cells (4,3),(5,3): one cell over the pit
    results.append(check("a fused crate with one cell over a pit stays up and moves on", res7 is not None))

    # 8. a glue room: the deep gap is a real barrier, so the room is unsolvable without glue, and solvable with it
    glue_rows = ["################", "#....####......#", "#....####......#", "#....####......#", "#..bb.DD.bp....#",
                 "#....####......#", "#....####......#", "#....####......#", "################"]
    no_glue = solve({"spawn": [1, 4], "rows": glue_rows, "glue": 0})
    results.append(check("the glue room is unsolvable without glue", no_glue["steps"] is None))
    with_glue = solve({"spawn": [1, 4], "rows": glue_rows, "glue": 1})
    results.append(check(f"the glue room is solvable with one glue charge ({with_glue['steps']} moves)", with_glue["steps"] is not None))

    print(f"{sum(results)}/{len(results)} checks passed")
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())
