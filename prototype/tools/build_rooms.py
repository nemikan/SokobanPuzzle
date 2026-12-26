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
from crate_solver import COLS, ROWS, DIRS, interior, parse, solve  # noqa: E402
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
CRATE_ROOMS = {
    "r0": {
        "name": "Crate Hall",
        "spawn": (2, 4),
        "hint": "Three crates, three plates. Push every crate onto a plate to open the gate to the east.",
        "rows": read_candidate("candidates_r0_r1.txt", 0),
    },
    "r1": {
        "name": "Storeroom",
        "spawn": (2, 4),
        "hint": "Crates and plates. Solve the room to unlock both chests.",
        "chests": ["c", "f"],
        "rows": read_candidate("candidates_r0_r1.txt", 1),
    },
    "r2": {
        "name": "Switch Room",
        "spawn": (7, 1),
        "hint": "Three crates, three plates again. Solving the room unlocks both chests.",
        "chests": ["h", "r"],
        "rows": read_candidate("candidates_r2.txt", 0),
    },
}

# Maze rooms: interiors carved by gen_maze_rooms.py. 'gaps' are the sides the room links to.
MAZE_ROOMS = {
    "r3": {"name": "Workshop", "spawn": (1, 4), "gaps": "NESW", "special": ["W"],
           "hint": "A maze of corridors with the workbench in it. Stand next to the bench, face it, and press E to craft. Crafting is permanent."},
    "r4": {"name": "North Pass", "spawn": (7, 7), "gaps": "NS", "special": [],
           "hint": "A maze. A boulder blocks the north exit. Stand next to it, face it, and press 1 for the Heavy Hammer."},
    "r5": {"name": "East Thicket", "spawn": (1, 4), "gaps": "WE", "special": [],
           "hint": "A maze. Vines cover the east exit. Face them and press 3 for the Precision Cutter, or 2 if the Hand Saw is fire-augmented."},
    "r6": {"name": "South Creek", "spawn": (7, 1), "gaps": "NS", "special": [],
           "hint": "A maze. A fallen log blocks the south exit. Face it and press 2 for the Hand Saw."},
    "r7": {"name": "Gatehouse", "spawn": (7, 4), "gaps": "SWNE", "special": ["B"],
           "hint": "All three routes meet here. Fit your crafted tool into its slot on the bag board (B) to open the door east."},
}

MAZE_SEEDS = {"r3": 3, "r4": 5, "r5": 8, "r6": 13, "r7": 21}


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
    """Put each char on a free floor cell so that all gap arrivals stay connected and the object can be reached."""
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
            walls, plates, _ = parse({"rows": flat, "spawn": spawn})
            if not reachable(walls, spawn, gaps_cells):
                rows[y][x] = "."
                continue
            if not neighbours_reachable(flat, spawn, ch, walls):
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
    walls, plates, _ = parse({"rows": rows, "spawn": room["spawn"]})
    # after solving, the arrivals of the room's links must stay reachable
    gaps = room.get("gaps_cells", [])
    chest_cells = {(x, y) for y, r in enumerate(rows) for x, ch in enumerate(r) if ch in "chrf"}
    if gaps and not reachable(walls | plates | chest_cells, room["spawn"], gaps):
        raise RuntimeError(f"{rid}: exits blocked after solving")
    return result


def main():
    rng = random.Random(42)
    out = {}
    for rid, room in CRATE_ROOMS.items():
        rows = room["rows"]
        assert len(rows) == ROWS and all(len(r) == COLS for r in rows), rid
        gaps = {"r0": "E", "r1": "WS", "r2": "NE"}[rid]
        gap_cells = arrive_cells(gaps)
        room["gaps_cells"] = gap_cells
        chests = room.get("chests", [])
        if chests:
            rows = place_objects(rows, room["spawn"], chests, gap_cells, rng)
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
        rows = build_maze(mrng, list(spec["gaps"]))
        gap_cells = arrive_cells(spec["gaps"])
        if spec["special"]:
            rows = place_objects(rows, spec["spawn"], spec["special"], gap_cells, rng)
        walls, _, _ = parse({"rows": rows, "spawn": spec["spawn"]})
        if not reachable(walls, spec["spawn"], gap_cells):
            raise RuntimeError(f"{rid}: exits not reachable")
        out[rid] = {
            "name": spec["name"],
            "spawn": list(spec["spawn"]),
            "hint": spec["hint"],
            "rows": rows,
            "solution": None,
            "shortest_moves": None,
            "pushes": None,
        }
        print(f"{rid}: maze ok, gaps {spec['gaps']}")
    OUT.write_text(json.dumps(out, indent=1), encoding="utf-8")
    print(f"wrote {OUT}")


if __name__ == "__main__":
    main()
