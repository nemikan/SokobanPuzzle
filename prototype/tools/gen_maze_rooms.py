"""Builds maze-like room interiors for the zone.

Each room is a 16x9 grid. Its interior (columns 1-14, rows 1-7) is carved as a maze with
corridors on odd cells, plus a few extra openings so the maze has loops. Every gap
cell that the room links to is carved and checked to be reachable from every other one.

Run from the project root:  python prototype/tools/gen_maze_rooms.py <seed> <room> [room ...]
Rooms are given as 'name:gaps', e.g. r4:N,S. Prints row strings ready to paste into zone.gd.
"""
import random
import sys
from collections import deque
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from crate_solver import COLS, ROWS, DIRS  # noqa: E402

GAP = {"N": (7, 0), "S": (7, 8), "W": (0, 4), "E": (15, 4)}
ARRIVE = {"N": (7, 1), "S": (7, 7), "W": (1, 4), "E": (14, 4)}


def carve_maze(rng):
    grid = [["#"] * COLS for _ in range(ROWS)]
    cells = [(x, y) for x in range(1, COLS - 1, 2) for y in range(1, ROWS - 1, 2)]
    start = cells[0]
    grid[start[1]][start[0]] = "."
    stack = [start]
    seen = {start}
    while stack:
        x, y = stack[-1]
        nbrs = []
        for dx, dy in ((2, 0), (-2, 0), (0, 2), (0, -2)):
            n = (x + dx, y + dy)
            if n in seen or not (1 <= n[0] <= COLS - 2 and 1 <= n[1] <= ROWS - 2):
                continue
            nbrs.append(n)
        if not nbrs:
            stack.pop()
            continue
        n = rng.choice(nbrs)
        grid[(y + n[1]) // 2][(x + n[0]) // 2] = "."
        grid[n[1]][n[0]] = "."
        seen.add(n)
        stack.append(n)
    return grid


def carve_to_cell(grid, cell):
    """Open a gap-adjacent cell and, if it is between maze cells, connect it to the maze."""
    x, y = cell
    grid[y][x] = "."
    if x % 2 == 1 and y % 2 == 1:
        return
    if x % 2 == 0 and y % 2 == 1:
        grid[y][x - 1 if x - 1 >= 1 else x + 1] = "."
    elif x % 2 == 1 and y % 2 == 0:
        grid[y - 1 if y - 1 >= 1 else y + 1][x] = "."
    else:
        # both even: connect toward the centre along x
        step = -1 if x > COLS // 2 else 1
        grid[y][x + step] = "."
        grid[y][x + 2 * step] = "."


def add_loops(grid, rng, count):
    walls = [(x, y) for x in range(1, COLS - 1) for y in range(1, ROWS - 1) if grid[y][x] == "#"]
    rng.shuffle(walls)
    added = 0
    for x, y in walls:
        if added >= count:
            break
        horiz = grid[y][x - 1] == "." and grid[y][x + 1] == "."
        vert = grid[y - 1][x] == "." and grid[y + 1][x] == "."
        if horiz != vert:
            grid[y][x] = "."
            added += 1


def reachable_all(grid, cells):
    start = cells[0]
    seen = {start}
    q = deque([start])
    while q:
        x, y = q.popleft()
        for dx, dy in DIRS.values():
            n = (x + dx, y + dy)
            if n in seen or not (1 <= n[0] <= COLS - 2 and 1 <= n[1] <= ROWS - 2):
                continue
            if grid[n[1]][n[0]] != ".":
                continue
            seen.add(n)
            q.append(n)
    return all(c in seen for c in cells)


def build(rng, gaps):
    for _ in range(1000):
        grid = carve_maze(rng)
        cells = [ARRIVE[g] for g in gaps]
        for c in cells:
            carve_to_cell(grid, c)
        add_loops(grid, rng, 3)
        if reachable_all(grid, cells):
            # the gap tiles themselves are the room's own walls; keep them as walls
            rows = []
            for y in range(ROWS):
                row = []
                for x in range(COLS):
                    if x in (0, COLS - 1) or y in (0, ROWS - 1):
                        row.append("#")
                    else:
                        row.append(grid[y][x])
                rows.append("".join(row))
            return rows
    raise RuntimeError("no maze found")


def main():
    seed = int(sys.argv[1])
    rng = random.Random(seed)
    for spec in sys.argv[2:]:
        name, gaps = spec.split(":")
        rows = build(rng, gaps.split(","))
        print(name)
        for r in rows:
            print(f'\t\t\t"{r}",')
        print()


if __name__ == "__main__":
    main()
