"""Searches for crate puzzle layouts that are deep enough for the zone.

Random interiors are generated for a given spawn point and exit cells. A layout is kept only if:
  - it is solvable from the spawn,
  - the shortest solution is at least MIN_STEPS moves,
  - the search explored at least MIN_STATES states (so the room is not just a straight push),
  - after solving, every exit cell is still reachable from the spawn.

Prints the best candidates as row strings ready to paste into zone.gd.
Run from the project root:  python prototype/tools/gen_crate_rooms.py [seed] [count]
Mechanic rooms:             python prototype/tools/gen_crate_rooms.py mech [seed] [count]

A mechanic room has a partition wall with a one-cell pit gate ('h'), a laser ('z' on a wall side) and a
switch ('s'), plus crates and plates. The pit gate is the only way past the partition, so the plates behind
it need the pit filled. A layout is kept only if its shortest solution is at least MECH_MIN_STEPS moves,
the search expanded at least MECH_MIN_STATES states (and at most MECH_MAX_EXPANDED), the shortest solution
passes a crate through the laser while a crate holds the switch, removing the pit makes the room harder
(unsolvable or longer), and every exit is still reachable after solving.
"""
import random
import sys
from collections import deque
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from crate_solver import COLS, ROWS, DIRS, interior, solve, Layout, replay  # noqa: E402

MIN_STEPS = 40
MIN_STATES = 3000
MECH_MIN_STEPS = 30
MECH_MIN_STATES = 3000
MECH_MAX_EXPANDED = 300000  # a candidate whose search needs more expansions is rejected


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


def wall_sides(rows, c):
    """Number of sides of cell c that are wall ('#') or the room edge."""
    return sum(1 for dx, dy in DIRS.values()
               if not interior((c[0] + dx, c[1] + dy)) or rows[c[1] + dy][c[0] + dx] == "#")


def mech_make(rng, spawn, exits):
    """One random mechanic layout, or None when the random cells do not fit.

    A partition wall splits the room and has a one-cell gate holding the pit ('h'). The player cannot
    pass a pit, so the plates east of the wall can only be reached by crates that fill the pit. Extra
    walls, the laser ('z') and the switch ('s') are placed at random. The rolling log is not placed."""
    rows = blank()
    for y in range(1, 8):
        rows[y][7] = "#"
    pit_gate = rng.randint(1, 7)
    rows[pit_gate][7] = "h"
    taken = set(exits) | {spawn}
    cells = [(x, y) for y in range(1, ROWS - 1) for x in range(1, COLS - 1) if rows[y][x] == "."]
    rng.shuffle(cells)
    for c in cells[:rng.randint(0, 2)]:
        if c not in taken:
            rows[c[1]][c[0]] = "#"
    free = [c for c in cells if rows[c[1]][c[0]] == "." and c not in taken]
    emitters = [c for c in free if wall_sides(rows, c) == 1]
    if not emitters:
        return None
    emitter = rng.choice(emitters)
    rows[emitter[1]][emitter[0]] = "z"
    flat = ["".join(r) for r in rows]
    beam = Layout({"spawn": spawn, "rows": flat}).beam
    west = [c for c in free if c[0] <= 6 and rows[c[1]][c[0]] == "." and c != emitter]
    east = [c for c in free if c[0] >= 8 and rows[c[1]][c[0]] == "." and c != emitter]
    rng.shuffle(west)
    rng.shuffle(east)
    switch_cands = [c for c in free if rows[c[1]][c[0]] == "." and c not in beam and c != emitter]
    if not switch_cands or len(west) < 4 or len(east) < 4:
        return None
    switch = switch_cands[0]
    rows[switch[1]][switch[0]] = "s"
    if switch in west:
        west.remove(switch)
    if switch in east:
        east.remove(switch)
    plates = rng.choice([2, 3])
    for x, y in east[:plates]:
        rows[y][x] = "p"
    for x, y in west[:plates + 1]:
        rows[y][x] = "b"
    return ["".join(r) for r in rows]


def mech_check(rows, spawn, exits):
    """(result, ok) for a mechanic layout: deep enough, the mechanics are used, exits stay reachable."""
    room = {"spawn": spawn, "rows": rows}
    result = solve(room, MECH_MAX_EXPANDED)
    if result["steps"] is None:
        return result, False
    if result["steps"] < MECH_MIN_STEPS or result["explored"] < MECH_MIN_STATES:
        return result, False
    # the shortest solution must pass a crate through a laser beam while a crate holds the switch
    if result["events"]["beam_pass"] < 1:
        return result, False
    # the pit must matter: without it the room is unsolvable (within the cap) or needs more moves.
    # The removed pit becomes a solid bench 'W', which does not change any laser's wall side.
    without = [r.replace("h", "W") for r in rows]
    alt = solve({"spawn": spawn, "rows": without}, MECH_MAX_EXPANDED)
    if alt["steps"] is not None and alt["steps"] <= result["steps"]:
        return result, False
    lay = Layout(room)
    final, _ = replay(lay, result["path"])
    # after solving: pits and logs still in place block the player, and so do the crates left on the board
    blocked = lay.solid | set(final[3]) | set(final[2]) | set(final[1])
    if not reachable(blocked, spawn, exits):
        return result, False
    return result, True


def find_mech(seed, count=1, spawn=(2, 4), exits=((14, 4),), tries=20000):
    """Search for mechanic layouts. Returns up to `count` (result, rows) pairs, deepest first."""
    rng = random.Random(seed)
    hits = []
    checked = 0
    while len(hits) < count and checked < tries:
        checked += 1
        rows = mech_make(rng, spawn, exits)
        if rows is None:
            continue
        result, ok = mech_check(rows, spawn, exits)
        if ok:
            hits.append((result, rows))
            # printed at once, so a search cut short by a time limit still leaves its finds
            print(f"hit after {checked} tries: steps={result['steps']} explored={result['explored']}", flush=True)
            for r in rows:
                print(f'\t\t\t"{r}",', flush=True)
    return checked, hits


def main_mech(argv):
    seed = int(argv[0]) if argv else 1
    count = int(argv[1]) if len(argv) > 1 else 3
    tries = int(argv[2]) if len(argv) > 2 else 20000
    checked, hits = find_mech(seed, count, tries=tries)
    print(f"checked={checked} found={len(hits)}")
    for result, rows in hits:
        print(f"steps={result['steps']} pushes={result['pushes']} explored={result['explored']} "
              f"events={dict(result['events'])} path={result['path']}")
        for r in rows:
            print(f'\t\t\t"{r}",')
        print()


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "mech":
        main_mech(sys.argv[2:])
        return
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
