"""The Quarry (q1) and Frost Hollow (h1): makes and proves their maps, and adds them to wild_rooms.json.

Quarry: a round boulder 'O' rolls until something stops it. It fills the chasm cell 'D' it drops into, and it smashes a rockfall 'o'
along with itself. Frost Hollow: the player slides on glare ice 'I' until something stops them.
Both are searched for from a seed and solved by walk() below, which follows the rules of game/wild.gd; the selftest plays every
stored key string in the game. Stored for each: "solution" (from the first door to the chest), "cross" (on to the far door) and
"back" (from the far door to the first, with the area as it was at first).
Run from the project root, after wild_layouts.py:  python prototype/tools/ring_layouts.py
"""
import json
import random
from collections import deque

from build_rooms import ROOT, make_panel

DIRS = {"N": (0, -1), "S": (0, 1), "W": (-1, 0), "E": (1, 0)}
W, H = 30, 18
NEAR, FAR = (14, 16), (14, 1)


def press(tiles, state, k):
    """One key. state: (x, y, boulders, changed cells). Returns the next state, or None when nothing moves."""
    x, y, balls, changed = state
    dx, dy = DIRS[k]
    now = dict(changed)

    def at(c):
        return now.get(c) or tiles.get(c, "#")

    n = (x + dx, y + dy)
    if n in balls:
        c, rest = n, balls - {n}
        while True:
            f = (c[0] + dx, c[1] + dy)
            t = at(f)
            if f in rest or t not in ".jDo":
                break
            if t in "Do":
                now[f] = "j" if t == "D" else "."
                return n[0], n[1], rest, frozenset(now.items())
            c = f
        return None if c == n else (n[0], n[1], rest | {c}, changed)
    if at(n) not in ".jI":
        return None
    while at(n) == "I":
        f = (n[0] + dx, n[1] + dy)
        if f in balls or at(f) not in ".jI":
            break
        n = f
    return n[0], n[1], balls, changed


def walk(tiles, start, goal, cap=250000):
    """Fewest keys from a state to a cell: (keys, state), or None."""
    seen, todo = {start: None}, deque([start])
    while todo:
        s = todo.popleft()
        if s[:2] == goal:
            end, keys = s, ""
            while seen[s]:
                s, k = seen[s]
                keys = k + keys
            return keys, end
        for k in DIRS:
            t = press(tiles, s, k)
            if t and t not in seen:
                seen[t] = (s, k)
                todo.append(t)
        if len(seen) > cap:
            return None
    return None


def parse(rows):
    tiles = {(x, y): c for y, r in enumerate(rows) for x, c in enumerate(r)}
    balls = frozenset(c for c, t in tiles.items() if t == "O")
    for c in balls:
        tiles[c] = "."
    return tiles, balls


def border(rng, thick):
    g = [["." for _ in range(W)] for _ in range(H)]
    for y in range(H):
        for x in range(W):
            edge = min(x, W - 1 - x, y, H - 1 - y)
            if edge < 1 or (edge < 3 and rng.random() < thick / (edge + 1)):
                g[y][x] = "#"
    for x, y in (NEAR, FAR):
        for a in (-1, 0, 1):
            g[y][x + a] = "."
    return g


def quarry(seed):
    rng = random.Random(seed)
    g = border(rng, 0.8)
    # a crooked chasm from the west side to the east
    y = 7
    for x in range(1, W - 1):
        if g[y][x] != "x":
            g[y][x] = "D"
        if x % 6 == 0:
            step = rng.choice((-1, 1)) if 6 <= y <= 9 else (1 if y < 6 else -1)
            y += step
            g[y][x] = "D"
    chasm = {x: max(yy for yy in range(H) if g[yy][x] == "D") for x in range(1, W - 1)}
    south = [(x, yy) for x in range(2, W - 2) for yy in range(chasm[x] + 1, H - 2)]
    north = [(x, yy) for x in range(2, W - 2) for yy in range(2, chasm[x] - 1)]
    for zone, rocks, balls in ((south, 26, 3), (north, 16, 2)):
        for x, yy in rng.sample(zone, rocks):
            g[yy][x] = "#"
        for x, yy in rng.sample(zone, balls):
            g[yy][x] = "O"
    # the chest stands in a niche on the near side, shut by a rockfall
    cx = rng.choice([x for x in range(4, W - 4) if abs(x - NEAR[0]) > 3])
    cy = H - 3
    for a, b, t in ((0, 0, "C"), (-1, 0, "#"), (1, 0, "#"), (0, 1, "#"), (0, -1, "."), (-1, -1, "#"), (1, -1, "#"), (0, -2, "o"), (-1, -2, "#"), (1, -2, "#")):
        g[cy + b][cx + a] = t
    for x, yy in (NEAR, FAR):
        g[yy][x] = "."
    return ["".join(r) for r in g], (cx, cy - 1)


def frost(seed):
    rng = random.Random(seed)
    g = border(rng, 0.7)
    for y in range(4, H - 4):
        for x in range(2, W - 2):
            if g[y][x] == "." and (3 < x < W - 4 or rng.random() < 0.6):
                g[y][x] = "I"
    lake = [(x, y) for y in range(4, H - 4) for x in range(3, W - 3)]
    for x, y in rng.sample(lake, 34):
        g[y][x] = "#"
    for x, y in rng.sample(lake, 5):
        g[y][x] = "."
    cx, cy = rng.randint(6, W - 7), rng.randint(7, H - 8)
    g[cy][cx] = "C"
    g[cy + 1][cx] = "."
    # the lake reaches from shore to shore, so nobody walks round it
    for y in range(6, H - 6):
        for x in (1, 2, W - 3, W - 2):
            g[y][x] = "#"
    return ["".join(r) for r in g], (cx, cy + 1)


def turns(keys):
    return sum(a != b for a, b in zip(keys, keys[1:]))


def best(make, seeds, ok):
    top = None
    for seed in seeds:
        rows, chest = make(seed)
        tiles, balls = parse(rows)
        start = (*NEAR, balls, frozenset())
        a = walk(tiles, start, chest, 60000)
        if not a:
            continue
        b = walk(tiles, a[1], FAR, 60000)
        if not b:
            continue
        c = walk(tiles, (*FAR, balls, frozenset()), NEAR, 60000)
        if not c or not ok(rows, a, b, c):
            continue
        score = turns(a[0]) + turns(b[0]) + turns(c[0]) * 0.5
        if top is None or score > top[0]:
            top = (score, seed, rows, a[0], b[0], c[0])
    return top


def main():
    data = json.loads((ROOT / "wild_rooms.json").read_text(encoding="utf-8"))
    # in the Quarry the chest and the crossing each take a boulder; on the ice each leg takes some thought
    q = best(quarry, range(260), lambda r, a, b, c: turns(a[0]) > 8 and turns(b[0]) > 8 and turns(c[0]) > 4)
    h = best(frost, range(500), lambda r, a, b, c: min(turns(a[0]), turns(b[0]), turns(c[0])) >= 6)
    for rid, got, name, biome, hint in (
            ("q1", q, "Rolling Quarry", "quarry", "Round boulders, a deep cut, and a chest behind a rockfall. What rolls keeps rolling."),
            ("h1", h, "Frost Hollow", "frost", "Glare ice from shore to shore. One step on it, and you go where it takes you.")):
        score, seed, rows, a, b, c = got
        print(f"{rid} {name}: seed {seed}, {len(a)} keys to the chest, {len(b)} on to the far door, {len(c)} back")
        print("\n".join(rows))
        rows = [r[:NEAR[0]] + "." + r[NEAR[0] + 1:] if y in (0, H - 1) else r for y, r in enumerate(rows)]
        data[rid] = {"name": name, "biome": biome, "spawn": list(NEAR), "hint": hint, "rows": rows, "solution": a, "cross": b, "back": c,
                     "pushes": turns(a), "chest": make_panel(rid), "pieces": [], "glue": 1, "gale": 1}
    (ROOT / "wild_rooms.json").write_text(json.dumps(data, indent=1), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
