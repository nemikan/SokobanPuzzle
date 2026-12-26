"""Searches for crate puzzle layouts that are deep enough for the zone.

Random interiors are generated for a given spawn point and exit cells. A layout is kept only if:
  - it is solvable from the spawn,
  - the shortest solution is at least MIN_STEPS moves,
  - the search explored at least MIN_STATES states (so the room is not just a straight push),
  - after solving, every exit cell is still reachable from the spawn.

Prints the best candidates as row strings ready to paste into zone.gd.
Run from the project root:  python prototype/tools/gen_crate_rooms.py [seed] [count]
"""
import random
import sys
from collections import deque
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from crate_solver import COLS, ROWS, DIRS, interior, solve  # noqa: E402

MIN_STEPS = 40
MIN_STATES = 3000


def blank():
    rows = [["#"] * COLS for _ in range(ROWS)]
    for y in range(1, ROWS - 1):
        for x in range(1, COLS - 1):
            rows[y][x] = "."
    return rows


def reachable(walls, start, goals):
    seen = {start}
    q = deque([start])
    while q:
        p = q.popleft()
        for dx, dy in DIRS.values():
            n = (p[0] + dx, p[1] + dy)
            if n in seen or n in walls or not interior(n):
                continue
            seen.add(n)
            q.append(n)
    return all(g in seen for g in goals)


def make(rng, spawn, exits, crates, plates, walls_n):
    rows = blank()
    cells = [(x, y) for y in range(1, ROWS - 1) for x in range(1, COLS - 1)]
    rng.shuffle(cells)
    taken = set(exits) | {spawn}
    # interior walls, placed as short segments
    placed = 0
    for c in cells:
        if placed >= walls_n:
            break
        if c in taken:
            continue
        x, y = c
        rows[y][x] = "#"
        placed += 1
    # plates and crates on free cells
    free = [c for c in cells if rows[c[1]][c[0]] == "." and c not in taken]
    rng.shuffle(free)
    plate_cells = free[:plates]
    for x, y in plate_cells:
        rows[y][x] = "p"
    crate_cells = free[plates:plates + crates]
    for x, y in crate_cells:
        rows[y][x] = "b"
    rows[spawn[1]][spawn[0]] = "."
    return ["".join(r) for r in rows]


def wall_set(rows):
    walls = set()
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch == "#":
                walls.add((x, y))
    return walls


def main():
    seed = int(sys.argv[1]) if len(sys.argv) > 1 else 1
    count = int(sys.argv[2]) if len(sys.argv) > 2 else 10
    spawn = tuple(int(v) for v in sys.argv[3].split(",")) if len(sys.argv) > 3 else (2, 4)
    rng = random.Random(seed)
    exits = [(7, 1), (7, 7), (1, 4), (14, 4)]
    hits = []
    tries = 0
    while len(hits) < count and tries < 200000:
        tries += 1
        crates = rng.choice([2, 3])
        rows = make(rng, spawn, exits, crates, crates, rng.randint(10, 22))
        room = {"spawn": spawn, "rows": rows}
        result = solve(room)
        if not result or result["steps"] is None:
            continue
        if result["steps"] < MIN_STEPS or result["explored"] < MIN_STATES:
            continue
        walls = wall_set(rows)
        plates = [(x, y) for y, r in enumerate(rows) for x, ch in enumerate(r) if ch == "p"]
        # check exits reachable with crates on plates (treat crates as walls)
        blocked = walls | set(plates)
        if not reachable(blocked, spawn, exits):
            continue
        hits.append((result, rows))
    print(f"tries={tries} found={len(hits)}")
    for result, rows in sorted(hits, key=lambda h: -h[0]["explored"])[:count]:
        print(f"steps={result['steps']} pushes={result['pushes']} explored={result['explored']}")
        for r in rows:
            print(f'\t\t\t"{r}",')
        print()


if __name__ == "__main__":
    main()
