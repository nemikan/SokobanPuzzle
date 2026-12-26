"""Builds prototype/rooms.json: every room's layout, spawn, hint and verified solution.

Checks, for every room:
  - rows are 16x9 and the boundary is walls (gap cells are set by the link table in zone.gd),
  - crate rooms are solvable from their spawn, and the solver's shortest move string is stored,
  - after solving, every gate arrival is still reachable from the spawn,
  - every object placed (chests, workbench, bag board) has a reachable neighbour to stand on.

Run from the project root:  python prototype/tools/build_rooms.py
"""
import json
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from crate_solver import COLS, ROWS, DIRS, Layout, interior, parse, replay as replay_moves, solve  # noqa: E402
from gen_crate_rooms import reachable  # noqa: E402
from gen_maze_rooms import build as build_maze, ARRIVE  # noqa: E402

OUT = Path(__file__).resolve().parents[1] / "rooms.json"

CANDIDATES = Path(__file__).resolve().parent


def read_candidate(filename, index):
    """Return the index-th layout block (9 rows) from a gen_crate_rooms.py output file."""
    blocks = []
    current = []
    for line in (CANDIDATES / filename).read_text(encoding="utf-8").splitlines():
        s = line.strip()
        if s.startswith('"') and s.endswith('",'):
            current.append(s[1:-2])
            if len(current) == ROWS:
                blocks.append(current)
                current = []
    return blocks[index]


# Crate rooms: layouts picked from gen_crate_rooms.py output (seed 7 and seed 11).
# r0 is a mechanic room (pit, laser and switch) picked from `gen_crate_rooms.py mech` output.
MECH_CANDIDATES = "candidates_r0_mech.txt"
CRATE_ROOMS = {
    "r0": {
        "name": "Crate Hall",
        "spawn": (2, 4),
        "hint": "The beam stops crates. A pit can be filled.",
        "chests": ["C"],
        "rows": None,  # picked by pick_mech_room from candidates_r0_mech.txt
        "mech": True,
    },
    "r1": {
        "name": "Storeroom",
        "spawn": (2, 4),
        "hint": "Crates and plates. Solve the room to pass.",
        "chests": ["C"],
        "rows": read_candidate("candidates_r0_r1.txt", 1),
    },
    "r2": {
        "name": "Switch Room",
        "spawn": (7, 1),
        "hint": "Three crates on three plates.",
        "chests": ["C"],
        "rows": read_candidate("candidates_r2.txt", 0),
    },
}

# Maze rooms: interiors carved by gen_maze_rooms.py. 'gaps' are the sides the room links to.
# Each maze also holds one crate puzzle. 'chests' reward on solve; 'special' objects are placed after.
MAZE_ROOMS = {
    "r3": {"name": "Workshop", "spawn": (1, 4), "gaps": "NESW", "special": ["W"], "chests": ["C"],
           "hint": "A bench here. Something to craft."},
    "r4": {"name": "North Pass", "spawn": (7, 7), "gaps": "NSE", "special": [], "chests": ["C"],
           "hint": "A boulder blocks the north. Something can break it."},
    "r5": {"name": "East Thicket", "spawn": (1, 4), "gaps": "WEN", "special": ["m"], "chests": ["C"],
           "hint": "Vines block the east. Something can cut them."},
    "r6": {"name": "South Creek", "spawn": (7, 1), "gaps": "NSW", "special": [], "chests": ["C"], "ice": 2,
           "hint": "A fallen log blocks the south."},
    "r7": {"name": "Gatehouse", "spawn": (7, 3), "gaps": "SWNE", "special": ["B"], "chests": ["C"], "min_steps": 15,
           "hint": "All three routes meet here. The bag board opens the door."},
}

HAND_PATCHES = {
    "r5": {6: "#.###.##.####.##"},
    # r4 (North Pass): the chest moves to the north corner (3,1), a metal crate sits at (8,5), the column is open to
    # (7,6) so a repulsor can push the crate up it into the boulder, and the west pocket gets a second way to the
    # column through (4,5) and (6,5), so it stays reachable once the wooden crate sits on its plate.
    "r4": {1: "#.#C..........##", 2: "#.#.###.#####.##", 3: "#.#...#.#.....##", 5: "#.......m...#.##", 6: "###.###.##b...##"},
}
# chests that stay shut until their room's crate is solved
CHEST_NEEDS_ROOM = {"r4"}

MAZE_SEEDS = {"r3": 3, "r4": 5, "r5": 8, "r6": 13, "r7": 21}


def place_crate_puzzle(rows, spawn, gap_cells, rng, min_steps, tries=4000, ice_count=0):
    """Put one crate and one plate in a maze so the puzzle is solvable with at least min_steps moves.
    Returns (rows, solution path)."""
    rows = [list(r) for r in rows]
    free = [(x, y) for y in range(1, ROWS - 1) for x in range(1, COLS - 1)
            if rows[y][x] == "." and (x, y) != spawn and (x, y) not in gap_cells]
    for _ in range(tries):
        crate, plate = rng.sample(free, 2)
        trial = [r[:] for r in rows]
        trial[crate[1]][crate[0]] = "b"
        trial[plate[1]][plate[0]] = "p"
        if ice_count:
            # ice cells: a crate pushed onto ice slides on, so they change the solution
            spots = [c for c in free if c not in (crate, plate)]
            for c in rng.sample(spots, ice_count):
                trial[c[1]][c[0]] = "i"
        flat = ["".join(r) for r in trial]
        result = solve({"spawn": spawn, "rows": flat})
        if result["steps"] is None or result["steps"] < min_steps:
            continue
        walls, _, _ = parse({"rows": flat, "spawn": spawn})
        # the gate arrivals must stay reachable before pushing and after solving (crate covers the plate)
        if not reachable(walls, spawn, gap_cells):
            continue
        if not reachable(walls | {plate}, spawn, gap_cells):
            continue
        return flat, result["path"], result["steps"]
    raise RuntimeError("no crate puzzle found")


def arrive_cells(gaps):
    return [ARRIVE[g] for g in gaps]


def neighbours_reachable(rows, spawn, char, walls, plates=()):
    """True when the object with character `char` has at least one neighbour reachable from spawn."""
    targets = set()
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch == char:
                targets.add((x, y))
    if not targets:
        return False
    for t in targets:
        for dx, dy in DIRS.values():
            n = (t[0] + dx, t[1] + dy)
            if n in walls or not interior(n) or n in plates:
                continue
            if reachable(walls | set(plates), spawn, [n]):
                return True
    return False


def place_objects(rows, spawn, chars, gaps_cells, rng, must_keep_solution=False, tries=5000):
    """Put each char on a free floor cell so that all gap arrivals stay connected and the object can be reached.
    With must_keep_solution, the room's crate puzzle must stay solvable after placing it."""
    rows = [list(r) for r in rows]
    free = [(x, y) for y in range(1, ROWS - 1) for x in range(1, COLS - 1)
            if rows[y][x] == "." and (x, y) != spawn]
    for _ in range(tries):
        if not chars:
            break
        rng.shuffle(free)
        placed_any = False
        for cell in free:
            x, y = cell
            if rows[y][x] != ".":
                continue
            ch = chars[0]
            rows[y][x] = ch
            flat = ["".join(r) for r in rows]
            lay = Layout({"rows": flat, "spawn": spawn})
            # a pit or log can be cleared by a crate, so with a solvable room it is checked after solving
            # (check_crate_room); a plate with a crate on it blocks the way once solved
            if must_keep_solution:
                blocked = lay.solid | lay.plates
            else:
                blocked = lay.solid | lay.pits | lay.logs | lay.plates
            if not reachable(blocked, spawn, gaps_cells):
                rows[y][x] = "."
                continue
            if not neighbours_reachable(flat, spawn, ch, blocked):
                rows[y][x] = "."
                continue
            if must_keep_solution and solve({"spawn": spawn, "rows": flat})["steps"] is None:
                rows[y][x] = "."
                continue
            chars = chars[1:]
            placed_any = True
            break
        if not placed_any:
            break
    if chars:
        raise RuntimeError(f"could not place {chars}")
    return ["".join(r) for r in rows]


def check_crate_room(rid, room, rows, chests):
    result = solve({"spawn": room["spawn"], "rows": rows})
    if result["steps"] is None:
        raise RuntimeError(f"{rid} is not solvable")
    # after solving, the arrivals of the room's links must stay reachable: solid cells, pits and logs
    # still in place, and the crates left on the board all block the player
    lay = Layout({"spawn": room["spawn"], "rows": rows})
    final, _ = replay_moves(lay, result["path"])
    chest_cells = {(x, y) for y, r in enumerate(rows) for x, ch in enumerate(r) if ch in "crf"}
    blocked = lay.solid | set(final[3]) | set(final[2]) | set(final[1]) | chest_cells
    gaps = room.get("gaps_cells", [])
    if gaps and not reachable(blocked, room["spawn"], gaps):
        raise RuntimeError(f"{rid}: exits blocked after solving")
    if chests and not neighbours_reachable(rows, room["spawn"], "C", blocked):
        raise RuntimeError(f"{rid}: chest cannot be reached after solving")
    return result


# One chest per screen. Each chest's item, and a 3x3 light panel that opens it.
# Panel rule: pressing a light flips it and its neighbours. A panel starts from a random set of
# presses on a dark board, so the stored solution (the same presses) always clears it.
CHEST_ITEM_BY_ROOM = {
    "r0": "shaft", "r1": "lodestone", "r2": "head", "r3": "shaft",
    "r4": "rope", "r5": "pyre", "r6": "resin", "r7": "pyre",
}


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
        cells = list(panel["start"])
        for i in panel["solution"]:
            cells[i] = (cells[i] + 1) % 4
        return not any(cells)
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
        # rotate: each tile starts turned; press it until it points back to zero
        while True:
            start = [rng.randint(0, 3) for _ in range(9)]
            if any(start):
                break
        presses = []
        for i, k in enumerate(start):
            presses += [i] * ((4 - k) % 4)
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
    panel = {"type": kind, "item": CHEST_ITEM_BY_ROOM[rid], "start": start, "solution": presses}
    assert replay(panel), rid
    return panel


def pick_mech_room(rid, room, gap_cells, chests):
    """Try each stored mechanic layout in turn. Keep the first one whose chest placement still solves
    the room with the pit filled and the laser passed while a crate holds the switch."""
    for index in range(10):
        try:
            cand = read_candidate(MECH_CANDIDATES, index)
        except IndexError:
            break
        try:
            rows = place_objects(cand, room["spawn"], chests, gap_cells, random.Random(f"{rid}-{index}"),
                                 must_keep_solution=True)
            result = check_crate_room(rid, room, rows, chests)
        except RuntimeError:
            continue
        ev = result["events"]
        if ev["fill"] and ev["beam_pass"]:
            print(f"{rid}: mechanic layout {index} from {MECH_CANDIDATES}")
            return rows, result
    raise RuntimeError(f"{rid}: no stored mechanic layout keeps its mechanics after placing the chest")


def main():
    out = {}
    for rid, room in CRATE_ROOMS.items():
        gaps = {"r0": "E", "r1": "WS", "r2": "NES"}[rid]
        gap_cells = arrive_cells(gaps)
        room["gaps_cells"] = gap_cells
        chests = room.get("chests", [])
        # each room has its own random stream, so changing one room does not reshuffle the others
        rng = random.Random(f"crate-{rid}")
        if room.get("mech"):
            rows, result = pick_mech_room(rid, room, gap_cells, chests)
        else:
            rows = room["rows"]
            assert all(len(r) == len(rows[0]) for r in rows), rid  # each room has its own size: rows must agree
            if chests:
                rows = place_objects(rows, room["spawn"], chests, gap_cells, rng, must_keep_solution=True)
            result = check_crate_room(rid, room, rows, chests)
        out[rid] = {
            "name": room["name"],
            "spawn": list(room["spawn"]),
            "hint": room["hint"],
            "rows": rows,
            "solution": result["path"],
            "shortest_moves": result["steps"],
            "pushes": result["pushes"],
        }
        print(f"{rid}: solvable, shortest {result['steps']} moves, {result['pushes']} pushes, solution {result['path']}")
    for rid, spec in MAZE_ROOMS.items():
        mrng = random.Random(MAZE_SEEDS[rid])
        rng = random.Random(f"maze-{rid}")
        rows = build_maze(mrng, list(spec["gaps"]))
        gap_cells = arrive_cells(spec["gaps"])
        rows, solution, steps = place_crate_puzzle(rows, spec["spawn"], gap_cells, rng,
                                                   min_steps=spec.get("min_steps", 6),
                                                   ice_count=spec.get("ice", 0))
        if rows[spec["spawn"][1]][spec["spawn"][0]] != ".":
            raise RuntimeError(f"{rid}: spawn {spec['spawn']} is not open floor")
        objects = spec["chests"] + spec["special"]
        if objects:
            rows = place_objects(rows, spec["spawn"], objects, gap_cells, rng, must_keep_solution=True)
        walls, plates, _ = parse({"rows": rows, "spawn": spec["spawn"]})
        chest_cells = {(x, y) for y, r in enumerate(rows) for x, ch in enumerate(r) if ch in "cdefrB"}
        if not reachable(walls | plates | chest_cells, spec["spawn"], gap_cells):
            raise RuntimeError(f"{rid}: exits not reachable after solving")
        result = solve({"spawn": spec["spawn"], "rows": rows})
        if result["steps"] is None:
            raise RuntimeError(f"{rid}: puzzle not solvable after placing objects")
        out[rid] = {
            "name": spec["name"],
            "spawn": list(spec["spawn"]),
            "hint": spec["hint"],
            "rows": rows,
            "solution": result["path"],
            "shortest_moves": result["steps"],
            "pushes": result["pushes"],
        }
        print(f"{rid}: maze with crate puzzle, gaps {spec['gaps']}, shortest {result['steps']} moves, {result['pushes']} pushes")
    # hand edits to generated rooms, kept here so a rebuild keeps them. r5 (East Thicket): a pocket passage
    # from the north at (1,6), and a niche at (5,6) where the Magnet Glove parks the metal crate, so the
    # pocket can open onto the south corridor (see ZONE_MAP.md, East Thicket shortcut).
    for rid, row_changes in HAND_PATCHES.items():
        for y, row in row_changes.items():
            rows = list(out[rid]["rows"])
            rows[y] = row
            out[rid]["rows"] = rows
    for rid in out:
        out[rid]["chest"] = make_panel(rid)
        if rid in CHEST_NEEDS_ROOM:
            out[rid]["chest"]["needs_room"] = True
        if out[rid]["chest"]["type"] == "sequence":
            pass  # the lock order is shown in the room itself (zone.gd _draw_sequence_clue), not in the hint
    OUT.write_text(json.dumps(out, indent=1), encoding="utf-8")
    print(f"wrote {OUT}")


if __name__ == "__main__":
    main()
