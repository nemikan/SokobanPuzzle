"""Tests for the two-cell log piece ('T' cells plus the room's "pieces" list) in crate_solver.py.

Run from the project root:  python prototype/tools/test_log_piece.py
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from crate_solver import COLS, Layout, solve, start_state, step, replay, piece_cells  # noqa: E402

# The Log Gap room (r8), saved in side_rooms.json so the solver test and the game's selftest share one layout.
# A wall line at row 4 with a two-cell gap of pits (7,4) and (8,4). One crate, one plate south of the gap.
# The crate can fill only one pit, so the second pit blocks it unless the log piece rolls onto both pits
# and falls in (the gap becomes floor).
import json  # noqa: E402

GAP_ROOM = json.loads((Path(__file__).resolve().parents[1] / "side_rooms.json").read_text(encoding="utf-8"))["r8"]


def without_piece(room):
    rows = [r.replace("T", ".") for r in room["rows"]]
    return {"spawn": room["spawn"], "rows": rows}


def check(name, cond):
    print(("ok   " if cond else "FAIL ") + name)
    return cond


def state_of(room, player, boxes, pieces, pits=None):
    lay = Layout(room)
    s = start_state(lay)
    pit_mask = s[3] if pits is None else pits
    box_mask = 0
    for c in boxes:
        box_mask |= 1 << (c[1] * COLS + c[0])
    return (player[1] * COLS + player[0], box_mask, s[2], pit_mask, tuple(sorted(pieces)))


def idx(c):
    return c[1] * COLS + c[0]


def main():
    results = []

    # 1. the gap room is solvable, and the solution uses the piece falling in
    res = solve(GAP_ROOM)
    results.append(check(f"gap room solvable ({res['steps']} moves)", res["steps"] is not None))
    results.append(check("solution makes the piece fall into the gap", res["events"].get("fall", 0) == 1))
    results.append(check("the log rolls along the upper room before it falls into the gap", res["events"].get("roll", 0) >= 2))

    # 2. the same room without the piece is not solvable: the crate fills one pit and is lost
    res2 = solve(without_piece(GAP_ROOM))
    results.append(check("gap room without the log is unsolvable", res2["steps"] is None and not res2.get("limit")))

    # 3. rolling: a crate pushing a piece across its length moves both cells one step, crate takes the cell
    room = {"spawn": (1, 1), "rows": ["#" * 16] + ["#" + "." * 14 + "#"] * 7 + ["#" * 16]}
    rows = [list(r) for r in room["rows"]]
    rows[3][5] = "T"; rows[3][6] = "T"  # piece at (5,3),(6,3)
    rows[2][5] = "b"                     # crate north of the piece's left cell
    room = {"spawn": (5, 1), "rows": ["".join(r) for r in rows], "pieces": [[5, 3, "H"]]}
    lay = Layout(room)
    st = start_state(lay)
    out = step(lay, st, "S")  # player at (5,1) walks S... crate at (5,2) is pushed S
    results.append(check("crate pushes the piece south", out is not None))
    if out is not None:
        new, ev = out
        cells = [piece_cells(p) for p in new[4]]
        results.append(check("piece moved to row 4", cells == [(idx((5, 4)), idx((6, 4)))]))
        results.append(check("crate landed on the piece's old cell", (new[1] >> idx((5, 3))) & 1 == 1))
        results.append(check("event is roll", "roll" in ev))

    # 4. shoving: a crate pushing the piece's end moves it one cell along its length
    rows = [list(r) for r in room["rows"]]
    rows[2][5] = "."; rows[3][5] = "T"; rows[3][6] = "T"; rows[3][4] = "b"
    room2 = {"spawn": (3, 2), "rows": ["".join(r) for r in rows], "pieces": [[5, 3, "H"]]}
    lay2 = Layout(room2)
    st2 = start_state(lay2)
    out2 = step(lay2, st2, "E")  # from (3,3)?  player spawn (3,2) cannot push; use a walk below
    # the crate is at (4,3) and the player must be at (3,3) to push east: step S then E
    s_mid = step(lay2, st2, "S")
    out2 = step(lay2, s_mid[0], "E") if s_mid else None
    results.append(check("crate shoves piece end east", out2 is not None))
    if out2 is not None:
        new, ev = out2
        cells = [piece_cells(p) for p in new[4]]
        results.append(check("piece shoved to (6,3),(7,3)", cells == [(idx((6, 3)), idx((7, 3)))]))
        results.append(check("crate landed on (5,3)", (new[1] >> idx((5, 3))) & 1 == 1))

    # 5. a piece cannot roll into a wall
    rows = [list(r) for r in room["rows"]]
    rows[3][5] = "T"; rows[3][6] = "T"; rows[2][5] = "b"; rows[4][5] = "#"; rows[4][6] = "#"
    room3 = {"spawn": (5, 1), "rows": ["".join(r) for r in rows], "pieces": [[5, 3, "H"]]}
    lay3 = Layout(room3)
    blocked = step(lay3, start_state(lay3), "S")
    results.append(check("piece does not roll into a wall", blocked is None))

    # 6. the player pushes the piece directly, like any block, and takes the cell it leaves
    rows = [list(r) for r in ["#" * 16] + ["#" + "." * 14 + "#"] * 7 + ["#" * 16]]
    rows[3][5] = "T"; rows[3][6] = "T"
    room4 = {"spawn": (4, 3), "rows": ["".join(r) for r in rows], "pieces": [[5, 3, "H"]]}
    lay4 = Layout(room4)
    out4 = step(lay4, start_state(lay4), "E")
    results.append(check("player pushes the piece east", out4 is not None))
    if out4 is not None:
        new, ev = out4
        results.append(check("player stands where the piece was", new[0] == idx((5, 3))))
        results.append(check("piece moved to (6,3),(7,3)", [piece_cells(p) for p in new[4]] == [(idx((6, 3)), idx((7, 3)))]))
        results.append(check("no crate was created", new[1] == 0))

    # 7. the Oil Arch: solvable only with the floor past the arch oiled (A), not without
    import json as _json
    side = _json.loads((Path(__file__).resolve().parents[1] / "side_rooms.json").read_text(encoding="utf-8"))
    arch_rows = side["r11"]["rows"]
    res_none = solve({"spawn": side["r11"]["spawn"], "rows": arch_rows})
    results.append(check("the Oil Arch is unsolvable without oil", res_none["steps"] is None))
    oiled = [list(r) for r in arch_rows]
    oiled[3][5] = "i"
    res_oil = solve({"spawn": side["r11"]["spawn"], "rows": ["".join(r) for r in oiled]})
    results.append(check(f"the Oil Arch is solvable with the floor past the arch oiled ({res_oil['steps']} moves)", res_oil["steps"] is not None))

    print(f"{sum(results)}/{len(results)} checks passed")
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())
