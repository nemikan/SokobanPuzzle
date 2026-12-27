"""Makes the boards for the obstacle mini-games and writes them, each with a solution, to obstacles.json.

vine  Pull the vines out one at a time. A vine slides out tip first, so its way to the edge has to be clear. Pulling one only
      ever frees space, so a board that can be cleared stays clearable whatever was pulled first.
rock  Strike a chunk: every touching chunk of the same colour breaks with it, and what is above drops down. The rock has to
      be gone within a number of strikes. The limit is the fewest that can do it, and always breaking the biggest lump fails.
log   Cut the log so that every piece weighs the same. The weights are positive, so there is one answer.
The same rules are in game/obstacle_panel.gd; the selftest plays every stored solution there.
Run from the project root:  python prototype/tools/obstacle_boards.py
"""
import json
import random
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
STEP = {"N": (0, -1), "S": (0, 1), "W": (-1, 0), "E": (1, 0)}


# ---------- vines ----------
def way_out(cells, d, w, h):
    x, y = cells[-1]
    dx, dy = STEP[d]
    out = []
    while 0 <= x + dx < w and 0 <= y + dy < h:
        x, y = x + dx, y + dy
        out.append((x, y))
    return out


def vine_board(seed, w=8, h=6):
    """Vines are put in one by one, each able to leave past those already there; the last one in is the first one out."""
    rng, vines, used = random.Random(seed), [], set()
    for _ in range(4000):
        if len(used) >= w * h * 0.86:
            break
        free = [(x, y) for x in range(w) for y in range(h) if (x, y) not in used]
        cells = [rng.choice(free)]
        for _ in range(rng.randint(2, 6) - 1):
            x, y = cells[-1]
            near = [(x + a, y + b) for a, b in STEP.values() if (x + a, y + b) in free and (x + a, y + b) not in cells]
            if not near:
                break
            cells.append(rng.choice(near))
        if len(cells) < 2:
            continue
        a, b = cells[-2:]
        d = next(k for k, s in STEP.items() if s == (b[0] - a[0], b[1] - a[1]))
        out = way_out(cells, d, w, h)
        if set(out) & (used | set(cells)):
            continue
        vines.append({"cells": cells, "dir": d})
        used |= set(cells)
    order = list(range(len(vines)))[::-1]
    # how many are free at the start: fewer is better
    free = sum(not set(way_out(v["cells"], v["dir"], w, h)) & used for v in vines)
    return free, len(used), {"w": w, "h": h, "vines": [{"cells": [list(c) for c in v["cells"]], "dir": v["dir"]} for v in vines], "solution": order}


# ---------- rock ----------
def strike(cols, x, y):
    """cols: a tuple of columns, each a string from the bottom up. Returns the rock after a strike and how much broke."""
    kind, todo, hit = cols[x][y], [(x, y)], {(x, y)}
    while todo:
        a, b = todo.pop()
        for dx, dy in STEP.values():
            n = (a + dx, b + dy)
            if n not in hit and 0 <= n[0] < len(cols) and 0 <= n[1] < len(cols[n[0]]) and cols[n[0]][n[1]] == kind:
                hit.add(n)
                todo.append(n)
    return tuple("".join(c for j, c in enumerate(col) if (i, j) not in hit) for i, col in enumerate(cols)), len(hit)


def strikes(cols):
    """Every different strike: (x, y, rock after, how much broke)."""
    seen = {}
    for x, col in enumerate(cols):
        for y in range(len(col)):
            after, n = strike(cols, x, y)
            seen.setdefault(after, (x, y, after, n))
    return list(seen.values())


def fewest(cols, cap):
    layer, seen = {cols: []}, {cols}
    for depth in range(cap + 1):
        for rock, path in layer.items():
            if not any(rock):
                return path
        if depth == cap:
            return None
        nxt = {}
        for rock, path in layer.items():
            for x, y, after, _ in strikes(rock):
                if after not in seen:
                    seen.add(after)
                    nxt[after] = path + [[x, y]]
        layer = nxt
        if len(seen) > 60000:
            return None


def greedy(cols):
    n = 0
    while any(cols):
        cols = max(strikes(cols), key=lambda s: s[3])[2]
        n += 1
    return n


def rock_board(seed, w=6, h=5):
    rng = random.Random(seed)
    while True:
        cols = tuple("".join(rng.choice("abc") for _ in range(h)) for _ in range(w))
        path = fewest(cols, 6)
        if path and 5 <= len(path) <= 6 and greedy(cols) > len(path):
            return {"w": w, "h": h, "cols": list(cols), "limit": len(path), "solution": path}


# ---------- log ----------
def log_board(seed, pieces):
    rng = random.Random(seed)
    while True:
        total, weights, cuts = rng.randint(9, 13), [], []
        for p in range(pieces):
            left, part = total, []
            while left:
                n = rng.randint(1, min(6, left))
                part.append(n)
                left -= n
            weights += part
            cuts.append(len(weights) - 1)
        if 9 <= len(weights) <= 11:
            return {"pieces": pieces, "weights": weights, "solution": cuts[:-1]}


def main():
    vines = sorted((vine_board(s) for s in range(400)), key=lambda b: (b[0], -b[1]))[:6]
    boards = {"vine": [b for _, _, b in vines], "rock": [rock_board(s) for s in range(6)], "log": [log_board(s, 3 + s % 2) for s in range(6)]}
    (ROOT / "obstacles.json").write_text(json.dumps(boards), encoding="utf-8", newline="\n")
    print("vines: free at the start, cells filled", [b[:2] for b in vines], "| rock limits", [b["limit"] for b in boards["rock"]], "| logs", [b["weights"] for b in boards["log"]])


if __name__ == "__main__":
    main()
