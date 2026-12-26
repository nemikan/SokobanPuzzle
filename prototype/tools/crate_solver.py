"""Checks every crate puzzle room in prototype/zone.gd.

For each room that has crates and plates, searches all push sequences from the room's
spawn point and reports:
  - whether the room can be solved at all,
  - the length of the shortest solution (moves, counting pushes as moves),
  - how many pushes that solution needs,
  - how many distinct states were explored.

Run from the project root:  python prototype/tools/crate_solver.py
"""
import re
import sys
from collections import deque
from pathlib import Path

ZONE = Path(__file__).resolve().parents[1] / "zone.gd"
COLS, ROWS = 16, 9
DIRS = {"N": (0, -1), "S": (0, 1), "W": (-1, 0), "E": (1, 0)}
SOLID = set("#WBCcdefhrkxgolv")  # walls, bench, bag board, chests, gates and blockers stay closed while solving


def load_rooms(text):
    rooms = {}
    # each room: "rN": { ... "spawn": Vector2i(x, y), ... "rows": [ "...", ... ], }
    for m in re.finditer(r'"(r\d)": \{(.*?)\n\t\},', text, re.S):
        rid, body = m.group(1), m.group(2)
        spawn = re.search(r'"spawn": Vector2i\((\d+), (\d+)\)', body)
        rows = re.findall(r'^\t\t\t"([^"]*)",$', body, re.M)
        rooms[rid] = {"spawn": (int(spawn.group(1)), int(spawn.group(2))), "rows": rows}
    return rooms


def parse(room):
    walls, plates, boxes = set(), set(), set()
    for y, row in enumerate(room["rows"]):
        for x, ch in enumerate(row):
            p = (x, y)
            if ch == "#" or ch in SOLID:
                walls.add(p)
            if ch == "p":
                plates.add(p)
            if ch == "b":
                boxes.add(p)
    return walls, plates, boxes


def interior(p):
    return 1 <= p[0] <= COLS - 2 and 1 <= p[1] <= ROWS - 2


LETTER = {(0, -1): "N", (0, 1): "S", (-1, 0): "W", (1, 0): "E"}


def ice_cells(room):
    return {(x, y) for y, row in enumerate(room["rows"]) for x, ch in enumerate(row) if ch == "i"}


def slide_end(beyond, step, walls, boxes, ice):
    """Where a crate that was pushed onto `beyond` finally stops. Only ice makes it keep moving."""
    dest = beyond
    while dest in ice:
        nxt = (dest[0] + step[0], dest[1] + step[1])
        if nxt in walls or nxt in boxes or not interior(nxt):
            break
        dest = nxt
    return dest


def solve(room):
    walls, plates, boxes0 = parse(room)
    ice = ice_cells(room)
    start_player = room["spawn"]
    if not plates:
        return None
    start = (start_player, frozenset(boxes0))
    q = deque([(start, 0, 0)])
    seen = {start: 0}
    parent = {start: None}
    while q:
        state, steps, pushes = q.popleft()
        player, boxes = state
        if plates <= boxes:
            moves = []
            cur = state
            while parent[cur] is not None:
                prev, letter = parent[cur]
                moves.append(letter)
                cur = prev
            return {"steps": steps, "pushes": pushes, "explored": len(seen), "path": "".join(reversed(moves))}
        for (dx, dy), letter in LETTER.items():
            nxt = (player[0] + dx, player[1] + dy)
            if nxt in walls or not interior(nxt):
                continue
            if nxt in boxes:
                beyond = (nxt[0] + dx, nxt[1] + dy)
                if beyond in walls or beyond in boxes or not interior(beyond):
                    continue
                landing = slide_end(beyond, (dx, dy), walls, boxes - {nxt}, ice)
                nb = frozenset((boxes - {nxt}) | {landing})
                new_state = (nxt, nb)
                np = pushes + 1
            else:
                new_state = (nxt, boxes)
                np = pushes
            if new_state not in seen:
                seen[new_state] = steps + 1
                parent[new_state] = (state, letter)
                q.append((new_state, steps + 1, np))
    return {"steps": None, "pushes": None, "explored": len(seen), "path": None}


def main():
    rooms = load_rooms(ZONE.read_text(encoding="utf-8"))
    failed = False
    for rid in sorted(rooms):
        result = solve(rooms[rid])
        if result is None:
            print(f"{rid}: no crate puzzle")
            continue
        if result["steps"] is None:
            failed = True
            print(f"{rid}: UNSOLVABLE (explored {result['explored']} states)")
        else:
            print(f"{rid}: solvable, shortest {result['steps']} moves, {result['pushes']} pushes, explored {result['explored']} states")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
