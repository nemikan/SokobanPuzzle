"""Checks every layout in room_layouts.py and writes it, with a solution, into rooms.json, side_rooms.json or zone2_rooms.json.

For every room:
  - it is 21 by 12 (or smaller), and the edge is wall (the doorways come from LINKS in zone.gd),
  - the crate puzzle is solved from the spawn, one stage after another, and the whole key string is stored,
  - every open doorway can be walked to from the spawn, before and after solving,
  - each proof holds (for example: no solution without the switch).
The selftest replays the stored solutions through the game. Chest panels of the main rooms are made here; side rooms
keep the chest stored in side_rooms.json. Rooms with no entry in LAYOUTS are left as they are.

Run from the project root:  python prototype/tools/build_rooms.py [room id ...]
"""
import ast
import json
import random
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pipe_boards
from room_layouts import LAYOUTS  # noqa: E402
from rooms_tool import solve_jobs  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
# doorways that can only be walked to after the room's own puzzle is solved, on purpose
BEHIND_PUZZLE = {("r0", "E"), ("r6", "S"), ("r11", "E"), ("r12", "N"),
                 ("r15", "E"), ("r16", "E"), ("r17", "E"), ("r18", "E"), ("r19", "E"), ("r20", "E"), ("r21", "E")}
FILES = ("rooms.json", "side_rooms.json", "zone2_rooms.json")


def door_cells():
    """{room id: [(side, x, y, blocker)]} read from LINKS in zone.gd."""
    text = (ROOT / "zone.gd").read_text(encoding="utf-8")
    body = re.search(r"var LINKS := (\[.*?\n\])", text, re.S).group(1)
    links = ast.literal_eval(re.sub(r"\n\s*#[^\n]*", "", re.sub(r"\],\s*#[^\n]*", "],", body)))
    out = {}
    for link in links:
        a, da, b, db, block = link[:5]
        out.setdefault(a, []).append((da, link[5] if len(link) > 5 else None, block))
        if b:
            out.setdefault(b, []).append((db, link[6] if len(link) > 6 else None, "."))
    return out


def middle(side, w, h):
    return {"N": ((w - 1) // 2, 0), "S": ((w - 1) // 2, h - 1), "W": (0, (h - 1) // 2), "E": (w - 1, (h - 1) // 2)}[side]


def job(rid, room, rows, **changes):
    out = {"id": rid, "rows": rows, "spawn": room["spawn"], "pieces": room.get("pieces", []), "weight": 2}
    out.update(changes)
    return out


def swap(rows, chars, to):
    return [r[0] + "".join(to if c in chars else c for c in r[1:-1]) + r[-1] for r in rows]


def only_stage(rows, cols):
    """The room with the crates and plates outside a column range frozen: crates as walls, plates as floor."""
    lo, hi = cols[:2]
    return ["".join(c if lo <= x <= hi else {"b": "X", "P": "X", "a": "X", "p": ".", "S": "M"}.get(c, c) for x, c in enumerate(r)) for r in rows]


def play(rid, room):
    """Solves the stages in order. Returns (key string, pushes and tool uses, the room afterwards)."""
    rows, path, actions = room["rows"], "", 0
    spawn = room["spawn"]
    for stage in room["stages"]:
        extra = stage[2] if len(stage) > 2 else {}
        if extra == "hold":
            extra = {"hold": True}
        # metal crates of the other parts stay put too
        here = ["".join("X" if c == "m" and not stage[0] <= x <= stage[1] else c for x, c in enumerate(r)) for r in only_stage(rows, stage)]
        res = solve_jobs([job(rid, room, here, spawn=spawn, **extra)])[0]
        if not res["solved"]:
            raise RuntimeError(f"{rid}: columns {stage} have no solution (states {res['states']}, gave up: {res['limit']})")
        path += res["path"]
        actions += res["actions"]
        lo, hi = stage[:2]
        after = []
        for y, r in enumerate(res["final"]):
            row = ""
            for x, c in enumerate(r):
                was = room["rows"][y][x]
                if c == "@":
                    spawn, c = [x, y], standing_on(was, res["turned"])
                row += rows[y][x] if not lo <= x <= hi and rows[y][x] in "bPpSm" else c
            after.append(row)
        rows = after
        if not any("p" in r for r in rows):
            rows = swap(rows, "g", ".")  # every plate is covered, so the inner gate is open
    return path, actions, rows, spawn


def standing_on(was, turned):
    """The tile under the player at the end of a stage, from the letter the layout started with."""
    if was in "wEuF":
        return "w" if (was in "wE") != turned else "u"
    return {"p": "p", "s": "s", "i": "i", "~": "~", "G": "~"}.get(was, ".")


def walkable(rows, start, handle=False):
    """Cells the player can walk to without pushing anything, turning any wheel on the way (a spindle needs the handle).
    A solved room's inner gates are open."""
    solved = not any("p" in r for r in rows)
    w, h, wheels = len(rows[0]), len(rows), "VU" if handle else "V"
    states = [rows, [r.translate(str.maketrans("wEuF", "uFwE")) for r in rows]]  # as it stands, and with the water swapped
    seen, todo = {(*start, 0)}, [(*start, 0)]
    while todo:
        x, y, turned = todo.pop()
        near = ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1))
        nexts = [(nx, ny, turned) for nx, ny in near if 0 < nx < w - 1 and 0 < ny < h - 1
                 and states[turned][ny][nx] in ".psijuEG" + ("g" if solved else "")]
        if any(rows[ny][nx] in wheels for nx, ny in near) and rows[y][x] not in "wEuF":
            nexts.append((x, y, 1 - turned))
        for n in nexts:
            if n not in seen:
                seen.add(n)
                todo.append(n)
    return {(x, y) for x, y, _ in seen}


def check_doors(rid, room, rows, start, doors, when):
    w, h = len(rows[0]), len(rows)
    seen = walkable(rows, start, rid == "r21")
    for side, cell, _ in doors:
        x, y = cell or middle(side, w, h)
        assert (y in (0, h - 1)) if side in "NS" else (x in (0, w - 1)), f"{rid}: doorway {side} {x},{y} is not on its side"
        step = {"N": (x, y + 1), "S": (x, y - 1), "W": (x + 1, y), "E": (x - 1, y)}[side]
        if step not in seen and not (when == "before" and (rid, side) in BEHIND_PUZZLE):
            raise RuntimeError(f"{rid}: the doorway {side} at {x},{y} cannot be walked to {when} solving")


def check_objects(rid, rows, start):
    """The chest, the workbench and the bag board can be stood next to once the room is solved."""
    seen = walkable(rows, start)
    for y, row in enumerate(rows):
        for x, c in enumerate(row):
            if c in "CWB" and not seen & {(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)}:
                raise RuntimeError(f"{rid}: {c} at {x},{y} cannot be reached after solving")


def check_proofs(rid, room):
    jobs = []
    for text, changes, _ in room["proofs"]:
        ch = dict(changes)
        rows = room["rows"]
        if "stage" in ch:
            rows = only_stage(rows, ch.pop("stage"))
        rows = swap(rows, ch.pop("without", ""), ".")
        rows = swap(rows, ch.pop("solid", ""), "X")
        for x, y, c in ch.pop("put", []):
            rows = [r[:x] + c + r[x + 1:] if yy == y else r for yy, r in enumerate(rows)]
        base = job(rid, room, rows)
        base.update(ch)
        jobs.append(base)
    if not jobs:
        return
    for (text, _, want), res in zip(room["proofs"], solve_jobs(jobs)):
        if res["limit"] or res["solved"] != want:
            raise RuntimeError(f"{rid}: proof failed: {text} (solved {res['solved']}, gave up {res['limit']}, states {res['states']})")
        print(f"    proved: {text}" + (f" ({res['actions']} actions)" if want else f" ({res['states']} states searched)"))


# One chest per screen. Each chest's item, and a 3x3 light panel that opens it.
# Panel rule: pressing a light flips it and its neighbours. A panel starts from a random set of
# presses on a dark board, so the stored solution (the same presses) always clears it.
# What each chest holds: the first item is the one drawn above it.
CHEST_ITEMS = {
    "r0": ["shaft"], "r1": ["rope", "jar", "glove"], "r2": ["head"], "r3": ["shaft", "blade"],
    "r4": ["lodestone", "shield"], "r5": ["feather"], "r6": ["hook", "resin"], "r7": ["pyre", "shaft"],
    "r8": ["shaft", "oilnut"], "r9": ["head", "blade"], "r10": ["hook", "rope"], "r13": ["feather", "pyre"], "r14": ["lodestone", "pyre"],
    "f1": ["feather", "shaft"], "f2": ["oilnut", "rope"],  # the forest (tools/wild_layouts.py)
    "q1": ["lodestone", "head"], "h1": ["feather", "jar"],  # the Quarry and Frost Hollow (tools/ring_layouts.py)
    "e1": ["pyre", "glove"],  # the Ember Caves (tools/ember_layouts.py)
    "r15": ["rope"], "r16": ["shaft"], "r17": ["handle"], "r18": ["resin", "jar"], "r19": ["lodestone", "glove"], "r20": ["blade", "hook"],
}


def chest_items(rid):
    first, *also = CHEST_ITEMS[rid]
    return {"item": first, "also": also}


def light_press(state, i):
    r, c = divmod(i, 3)
    out = list(state)
    for dr, dc in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
        rr, cc = r + dr, c + dc
        if 0 <= rr < 3 and 0 <= cc < 3:
            out[rr * 3 + cc] ^= 1
    return out


PANEL_TYPE_BY_ROOM = {
    "r0": "lights", "r1": "count_match", "r2": "rotate", "r3": "lights",
    "r4": "sequence", "r5": "toggle_chain", "r6": "lights", "r7": "sequence",
    "f1": "lights", "f2": "count_match", "q1": "sequence", "h1": "toggle_chain", "e1": "lights",
    "r15": "toggle_chain", "r16": "rotate", "r17": "count_match", "r18": "lights", "r19": "sequence", "r20": "toggle_chain",
}
COLOUR_NAMES = ["red", "blue", "green", "gold"]
CHAIN_TARGET = [1, 0, 1] * 3


def chain_press(state, i):
    """toggle_chain: a press flips its row and the row below it (no wrap)."""
    r = i // 3
    out = list(state)
    for row in (r, r + 1):
        if row < 3:
            for c in range(3):
                out[row * 3 + c] ^= 1
    return out


def count_path(steps, target):
    """Shortest press list that makes the wrapping display (mod 10, from 0) show target, or None."""
    prev = {0: None}
    queue = [0]
    while queue:
        shown = queue.pop(0)
        if shown == target:
            path = []
            while prev[shown] is not None:
                shown, btn = prev[shown]
                path.append(btn)
            return path[::-1]
        for btn, step in enumerate(steps):
            nxt = (shown + step) % 10
            if nxt not in prev:
                prev[nxt] = (shown, btn)
                queue.append(nxt)
    return None


def replay(panel):
    """Apply the stored presses to the start state and report whether the panel is solved."""
    kind = panel["type"]
    if kind == "toggle_chain":
        cells = list(panel["start"])
        for i in panel["solution"]:
            cells = chain_press(cells, i)
        return cells == CHAIN_TARGET
    if kind == "count_match":
        target = panel["start"][0]
        shown = 0
        for i in panel["solution"]:
            shown = (shown + panel["start"][1 + i]) % 10
        return shown == target
    if kind == "lights":
        cells = list(panel["start"])
        for i in panel["solution"]:
            cells = light_press(cells, i)
        return not any(cells)
    if kind == "rotate":
        tiles = panel["start"]["tiles"]
        for i in panel["solution"]:
            tiles = pipe_boards.press(panel["start"], tiles, i)
        return pipe_boards.solved(panel["start"], tiles)
    if kind == "sequence":
        target = panel["start"]
        progress = 0
        for i in panel["solution"]:
            if i == target[progress]:
                progress += 1
            else:
                progress = 1 if i == target[0] else 0
        return progress == len(target)
    raise ValueError(kind)


def make_panel(rid):
    rng = random.Random(f"panel-{rid}")
    kind = PANEL_TYPE_BY_ROOM[rid]
    if kind == "lights":
        while True:
            presses = sorted(rng.sample(range(9), rng.randint(4, 6)))
            start = [0] * 9
            for i in presses:
                start = light_press(start, i)
            if any(start):
                break
    elif kind == "sequence":
        # press the four colours in the order the room's hint gives
        start = [0, 1, 2, 3]
        rng.shuffle(start)
        presses = list(start)
    elif kind == "rotate":
        # a hand-picked pipe board, checked by its own solver (tools/pipe_boards.py)
        start, presses = pipe_boards.check(rid)
    elif kind == "toggle_chain":
        # every start is clearable: the row effects are independent, so try each set of row presses
        while True:
            start = [rng.randint(0, 1) for _ in range(9)]
            presses = None
            for mask in range(1, 8):
                rows_pressed = [r for r in range(3) if mask >> r & 1]
                cells = list(start)
                for r in rows_pressed:
                    cells = chain_press(cells, r * 3)
                if cells == CHAIN_TARGET:
                    presses = [r * 3 for r in rows_pressed]
                    break
            if presses:
                break
    elif kind == "count_match":
        # three buttons add a step each to a display that wraps at 10; the target is reached by BFS
        while True:
            steps = rng.sample(range(1, 6), 3)
            target = rng.randint(1, 9)
            presses = count_path(steps, target)
            if presses:
                break
        start = [target] + steps
    else:
        raise ValueError(kind)
    panel = {"type": kind, **chest_items(rid), "start": start, "solution": presses}
    assert replay(panel), rid
    return panel


def main():
    files = {name: json.loads((ROOT / name).read_text(encoding="utf-8")) for name in FILES if (ROOT / name).exists()}
    files.setdefault("zone2_rooms.json", {})
    doors = door_cells()
    only = sys.argv[1:]
    for rid, room in LAYOUTS.items():
        if only and rid not in only:
            continue
        rows = room["rows"]
        assert len(rows) <= 12 and len({len(r) for r in rows}) == 1 and len(rows[0]) <= 21, f"{rid}: size"
        assert set(rows[0] + rows[-1] + "".join(r[0] + r[-1] for r in rows)) <= set("#.g"), f"{rid}: edge"
        rows = room["rows"] = ["#" * len(r) if y in (0, len(rows) - 1) else "#" + r[1:-1] + "#" for y, r in enumerate(rows)]
        check_doors(rid, room, rows, room["spawn"], doors[rid], "before")
        path, actions, after, end = play(rid, room)
        check_doors(rid, room, after, end, doors[rid], "after")
        if not room.get("nook"):
            check_objects(rid, after, end)
        zone2 = room.get("zone") == 2
        side = rid in files["side_rooms.json"]
        entry = files["zone2_rooms.json" if zone2 else "side_rooms.json" if side else "rooms.json"].setdefault(rid, {})
        entry.pop("shortest_moves", None)
        entry.update({"name": room["name"], "spawn": room["spawn"], "hint": room["hint"], "rows": rows,
                      "solution": path, "pushes": actions})
        if zone2:
            entry["zone"] = 2
            entry["chest"] = make_panel(rid) if rid in CHEST_ITEMS else {}
        if side or zone2:
            entry["pieces"] = room.get("pieces", [])
            if side and rid in CHEST_ITEMS:
                entry["chest"].update(chest_items(rid))
            for t in ("glue", "gale"):
                if t in room.get("tools", {}):
                    entry[t] = room["tools"][t]
        else:
            entry["chest"] = make_panel(rid)
            if room.get("chained"):
                entry["chest"]["needs_room"] = True
        if entry["chest"].get("item") and not entry["chest"].get("needs_room"):
            x, y = next((x, y) for y, r in enumerate(rows) for x, c in enumerate(r) if c == "C")
            assert not walkable(rows, room["spawn"]) & {(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)}, f"{rid}: the chest can be reached without the puzzle"
        print(f"{rid} {room['name']}: solved, {len(path)} key presses, {actions} pushes or tool uses")
        check_proofs(rid, room)
    for name, data in files.items():
        (ROOT / name).write_text(json.dumps(data, indent=1), encoding="utf-8")


if __name__ == "__main__":
    main()
