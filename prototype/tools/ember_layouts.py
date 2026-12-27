"""The Ember Caves (e1): makes and proves the map, and adds it to wild_rooms.json.

Crust 'K' holds the player once and falls into the lava 'M' when they step off it. The gate 'G' opens when every brazier 'F' has been
lit by standing on it; from its far side it can always be lifted. Basalt '.' never breaks. So the question is the order of the
braziers: a first guess that runs to the nearest one each time must fail on the chosen map.
A winning walk is laid first and the rest of the lake is filled in around it, so every map has a solution.
Run from the project root, after ring_layouts.py:  python prototype/tools/ember_layouts.py
"""
import json
import random
from collections import deque

from build_rooms import ROOT, make_panel

DIRS = {"N": (0, -1), "S": (0, 1), "W": (-1, 0), "E": (1, 0)}
W, H = 30, 18
NEAR, FAR, GATE, CHEST = (1, 8), (14, 1), (14, 4), (17, 2)


def around(c):
    return [(k, (c[0] + dx, c[1] + dy)) for k, (dx, dy) in DIRS.items()]


def path(tiles, a, goals, broken=frozenset(), gate=False):
    """The shortest keys from a to any goal over what still stands, and the cells they pass."""
    seen, todo = {a: ("", (a,))}, deque([a])
    while todo:
        c = todo.popleft()
        if c in goals:
            return seen[c]
        for k, n in around(c):
            if n not in seen and n not in broken and tiles.get(n) in (".KFG" if gate else ".KF"):
                seen[n] = (seen[c][0] + k, seen[c][1] + (n,))
                todo.append(n)
    return None


def nearest_first(tiles, fires):
    """The first guess: always the nearest unlit brazier. True when it gets everywhere."""
    at, broken, left = NEAR, set(), set(fires)
    while left:
        got = path(tiles, at, left, frozenset(broken))
        if not got:
            return False
        broken |= {c for c in got[1][:-1] if tiles[c] == "K"}
        at = got[1][-1]
        left -= set(got[1])
    return path(tiles, at, {(GATE[0], GATE[1] + 1)}, frozenset(broken)) is not None


def make(seed):
    rng = random.Random(seed)
    lake = {(x, y) for x in range(3, W - 2) for y in range(6, H - 2)}
    end = (GATE[0], GATE[1] + 1)
    # the winning walk: it wanders over the lake two cells at a time, never through its own path, and ends below the gate
    at, walk, used = (3, 8), [(3, 8)], {(3, 8)}
    for _ in range(400):
        opts = []
        for _, (x, y) in around(at):
            far = (2 * x - at[0], 2 * y - at[1])
            if far in lake and far not in used and (x, y) not in used:
                opts.append(((x, y), far))
        if not opts:
            break
        mid, far = rng.choice(opts)
        walk += [mid, far]
        used |= {mid, far}
        at = far
        if len(walk) > 66 and far[1] <= 7 and abs(far[0] - end[0]) < 8:
            break
    if not 60 < len(walk) < 110 or at[1] > 7:
        return None
    while at[1] > 6:
        at = (at[0], at[1] - 1)
        if at in used:
            return None
        walk.append(at); used.add(at)
    while at[0] != end[0]:
        at = (at[0] + (1 if end[0] > at[0] else -1), at[1])
        if at in used:
            return None
        walk.append(at); used.add(at)
    walk.append(end)
    tiles = {(x, y): "#" for x in range(W) for y in range(H)}
    for x, y in lake:
        tiles[x, y] = "M"
    for c in walk:
        tiles[c] = "K"
    fires = [walk[i] for i in sorted(rng.sample(range(8, len(walk) - 4), 5))]
    for c in fires:
        tiles[c] = "F"
    # wrong turns: crust between two parts of the walk
    for c in rng.sample(sorted(lake - used), 46):
        if sum(n in used for _, n in around(c)) >= 2:
            tiles[c] = "K"
    for c in [(1, 7), (2, 7), (1, 8), (2, 8), (1, 9), (2, 9), end]:
        tiles[c] = "."
    for x in range(11, 18):
        for y in range(1, 4):
            tiles[x, y] = "."
    tiles[GATE], tiles[CHEST] = "G", "C"
    if nearest_first(tiles, fires):
        return None
    keys = path(tiles, NEAR, {(3, 8)})[0]
    keys += "".join(next(k for k, n in around(a) if n == b) for a, b in zip(walk, walk[1:]))
    return tiles, keys, fires


def main():
    found = []
    for seed in range(6000):
        got = make(seed)
        if got:
            tiles, keys, fires = got
            wrong = sum(sum(tiles[n] in "KF." for _, n in around(c)) > 2 for c in tiles if tiles[c] in "KF")
            found.append((wrong, seed, got))
    wrong, seed, (tiles, keys, fires) = max(found, key=lambda f: f[:2])
    rows = ["".join(tiles[x, y] for x in range(W)) for y in range(H)]
    print(f"{len(found)} maps; seed {seed}: {len(keys)} keys, {wrong} forks, {len(fires)} braziers")
    print("\n".join(rows))
    to_chest = "NN" + path(tiles, (GATE[0], GATE[1] - 1), {(CHEST[0] - 1, CHEST[1])})[0]
    back = path(tiles, FAR, {NEAR}, gate=True)
    assert back, "no way back from the far door"
    cross = path(tiles, (CHEST[0] - 1, CHEST[1]), {FAR})[0]
    data = json.loads((ROOT / "wild_rooms.json").read_text(encoding="utf-8"))
    data["e1"] = {"name": "Ember Caves", "biome": "ember", "spawn": list(NEAR), "rows": rows,
                  "hint": "The crust holds you once, then it is gone. A gate waits for the braziers.",
                  "solution": keys + to_chest, "cross": cross, "back": back[0], "pushes": len(fires), "chest": make_panel("e1"), "pieces": [], "glue": 1, "gale": 1}
    (ROOT / "wild_rooms.json").write_text(json.dumps(data, indent=1), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
