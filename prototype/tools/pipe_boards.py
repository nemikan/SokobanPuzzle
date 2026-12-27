"""The pipe panel boards, a solver for them, and a search for new ones.

Water comes in from the left of row "in" and must reach every drain (right of each row in "out"), with no open
end spilling. Each piece is a mask of its open ends: N=1, E=2, S=4, W=8. A press turns a piece a quarter turn
clockwise, and its linked partner with it. Bolted ("fixed") pieces do not turn. The rules match
game/panels/pipe_panel.gd.

    python pipe_boards.py            check every board and print its figures
    python pipe_boards.py search r2  try random boards with that room's settings and print the best
"""
import random
import sys

N, E, S, W = 1, 2, 4, 8
STEP = {N: (0, -1), E: (1, 0), S: (0, 1), W: (-1, 0)}
BACK = {N: S, E: W, S: N, W: E}
ART = {5: "│", 10: "─", 3: "└", 6: "┌", 12: "┐", 9: "┘", 7: "├", 14: "┬", 13: "┤", 11: "┴", 15: "┼"}

# Rows are the pieces as the chest first shows them.
BOARDS = {
    "r2": {"rows": ["│──┘", "┐┬│└", "│└││", "└─│─"], "in": 0, "out": [2, 3], "fixed": [5, 9, 12], "links": []},
    "r16": {"rows": ["├│─┐┘", "─┌─┌│", "─┘│─┐", "┐││─│"], "in": 0, "out": [0, 3], "fixed": [3, 6, 13],
            "links": [[0, 11], [4, 8], [1, 14]]},
}

SETTINGS = {
    "r2": {"w": 4, "h": 4, "drains": 2, "fixed": 3, "links": 0},
    "r16": {"w": 5, "h": 4, "drains": 2, "fixed": 3, "links": 3},
}


def turn(mask, k=1):
    for _ in range(k % 4):
        mask = ((mask << 1) | (mask >> 3)) & 15
    return mask


def panel_start(board):
    """The board as stored in the room data: the panel's start state."""
    code = {v: k for k, v in ART.items()}
    rows = board["rows"]
    return {"w": len(rows[0]), "h": len(rows), "tiles": [code[c] for r in rows for c in r],
            "in": board["in"], "out": board["out"], "fixed": board["fixed"], "links": board["links"]}


def press(start, tiles, i):
    out = list(tiles)
    if i in start["fixed"]:
        return out
    group = next((g for g in start["links"] if i in g), [i])
    for c in group:
        out[c] = turn(out[c])
    return out


def flow(start, tiles):
    """(wet cells, spilling ends, drains fed) for a board as it stands."""
    w, h = start["w"], start["h"]
    first = start["in"] * w
    wet, leaks, fed = [], 0, 0
    if tiles[first] & W:
        wet.append(first)
    for c in wet:  # wet grows while it is walked
        x, y = c % w, c // w
        for d, (dx, dy) in STEP.items():
            if not tiles[c] & d:
                continue
            nx, ny = x + dx, y + dy
            if 0 <= nx < w and 0 <= ny < h:
                if not tiles[ny * w + nx] & BACK[d]:
                    leaks += 1
                elif ny * w + nx not in wet:
                    wet.append(ny * w + nx)
            elif d == E and nx == w and y in start["out"]:
                fed += 1
            elif not (d == W and c == first):
                leaks += 1
    return wet, leaks, fed


def solved(start, tiles):
    wet, leaks, fed = flow(start, tiles)
    return bool(wet) and leaks == 0 and fed == len(start["out"])


def solve(start, limit=200000):
    """Every solution, as {wet pieces: fewest presses}, and the number of placements tried.
    Follows the water from the inlet, choosing each piece's turn when the water first reaches it."""
    w, h, tiles = start["w"], start["h"], start["tiles"]
    group_of = {c: (c,) for c in range(w * h)}
    for g in start["links"]:
        for c in g:
            group_of[c] = tuple(g)
    first = start["in"] * w
    found, tried = {}, [0]

    def place(queue, done, turns):
        if tried[0] > limit:
            return
        if not queue:
            if all((r * w + w - 1) in done and done[r * w + w - 1] & E for r in start["out"]):
                key = frozenset(done.items())
                presses = []
                for g, k in turns.items():
                    presses += [g[0]] * k
                if key not in found or len(presses) < len(found[key]):
                    found[key] = sorted(presses)
            return
        c, rest = queue[0], queue[1:]
        g = group_of[c]
        if g in turns:
            options = [turns[g]]
        else:
            options = [0] if any(i in start["fixed"] for i in g) else [0, 1, 2, 3]
        for k in options:
            tried[0] += 1
            mask = turn(tiles[c], k)
            more, ok = list(rest), True
            x, y = c % w, c // w
            for d, (dx, dy) in STEP.items():
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h:
                    n = ny * w + nx
                    if n in done:
                        ok = bool(mask & d) == bool(done[n] & BACK[d])
                    elif mask & d:
                        # a piece already turned (by its partner) or bolted must open back
                        ng = group_of[n]
                        if ng in turns or ng == g or n in start["fixed"]:
                            ok = bool(turn(tiles[n], turns.get(ng, k if ng == g else 0)) & BACK[d])
                        if n not in more:
                            more.append(n)
                elif mask & d:
                    ok = (d == E and nx == w and y in start["out"]) or (d == W and c == first)
                if not ok:
                    break
            if ok:
                place(more, {**done, c: mask}, {**turns, g: k})

    # the inlet's piece must face the water
    if any(turn(tiles[first], k) & W for k in ([0] if first in start["fixed"] else range(4))):
        g = group_of[first]
        for k in ([0] if any(i in start["fixed"] for i in g) else range(4)):
            if turn(tiles[first], k) & W:
                place([first], {}, {g: k})
    return found, tried[0]


def check(rid):
    """The panel entry for a room: its start and the fewest presses that solve it. Raises if the board is bad."""
    start = panel_start(BOARDS[rid])
    assert not solved(start, start["tiles"]) and flow(start, start["tiles"])[2] == 0, f"{rid}: starts fed"
    found, _tried = solve(start)
    assert found, f"{rid}: no solution"
    best = min(found.values(), key=len)
    tiles = start["tiles"]
    for i in best:
        tiles = press(start, tiles, i)
    assert solved(start, tiles), f"{rid}: the solver and the rules disagree"
    return start, best


def candidate(rng, cfg):
    """A random board built around a water network that reaches the drains, then scrambled."""
    w, h = cfg["w"], cfg["h"]
    first_row = rng.randrange(h)
    out = sorted(rng.sample(range(h), cfg["drains"]))
    masks = [0] * (w * h)
    masks[first_row * w] |= W
    tree = [first_row * w]
    for r in out:  # walk at random from the network to each drain
        target = r * w + w - 1
        while target not in tree:
            path = [rng.choice(tree)]
            while path[-1] not in tree[:0] and path[-1] != target:
                x, y = path[-1] % w, path[-1] // w
                nexts = [(d, (y + dy) * w + x + dx) for d, (dx, dy) in STEP.items()
                         if 0 <= x + dx < w and 0 <= y + dy < h]
                nexts = [(d, n) for d, n in nexts if n not in path and n not in tree]
                if not nexts:
                    break
                path.append(rng.choice(nexts)[1])
            if path[-1] == target:
                for a, b in zip(path, path[1:]):
                    d = next(d for d, (dx, dy) in STEP.items() if (a % w + dx, a // w + dy) == (b % w, b // w))
                    masks[a] |= d
                    masks[b] |= BACK[d]
                    tree.append(b)
        masks[target] |= E
    if any(bin(masks[c]).count("1") > 3 or bin(masks[c]).count("1") < 2 for c in tree):
        return None
    for c in range(w * h):
        if not masks[c]:
            masks[c] = turn(rng.choice([3, 3, 5, 7]), rng.randrange(4))
    fixed = sorted(rng.sample(range(w * h), cfg["fixed"]))
    free = [c for c in range(w * h) if c not in fixed]
    rng.shuffle(free)
    links = [sorted(free[2 * i:2 * i + 2]) for i in range(cfg["links"])]
    start = {"w": w, "h": h, "in": first_row, "out": out, "fixed": fixed, "links": links, "tiles": masks}
    scrambled = masks
    for c in range(w * h):
        if not any(c == g[1] for g in links):
            for _ in range(rng.randrange(4)):
                scrambled = press(start, scrambled, c)
    start["tiles"] = scrambled
    return start


def search(rid, seed=1, tries=4000):
    rng = random.Random(f"{rid}-{seed}")
    cfg = SETTINGS[rid]
    best = None
    for _ in range(tries):
        start = candidate(rng, cfg)
        if not start or flow(start, start["tiles"])[2] or len(flow(start, start["tiles"])[0]) > 2:
            continue
        found, tried = solve(start, 60000)
        if len(found) != 1 or tried > 60000:
            continue
        wet, presses = next(iter(found.items()))
        tees = sum(bin(m).count("1") == 3 for _c, m in wet)
        linked = sum(any(c in g for c, _m in wet) for g in start["links"])
        if not tees or len(wet) < cfg["w"] * cfg["h"] * 0.55 or not 8 <= len(presses) <= 18 or linked < cfg["links"]:
            continue
        # the hardest board: the one where following the water runs into the most dead ends
        score = tried + 10 * len(wet)
        if best is None or score > best[0]:
            best = (score, start, presses, len(wet), tried)
    return best


def show(start):
    return [''.join(ART[m] for m in start["tiles"][y * start["w"]:(y + 1) * start["w"]]) for y in range(start["h"])]


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    if sys.argv[1:2] == ["search"]:
        _score, start, presses, wet, tried = search(sys.argv[2], *map(int, sys.argv[3:]))
        print(f'{{"rows": {show(start)}, "in": {start["in"]}, "out": {start["out"]}, '
              f'"fixed": {start["fixed"]}, "links": {start["links"]}}}')
        print(f"{len(presses)} presses, {wet} wet pieces, {tried} placements tried")
    else:
        for rid in BOARDS:
            start, best = check(rid)
            found, tried = solve(start)
            print(f"{rid}: {len(found)} solution(s), {len(best)} presses, {tried} placements tried")
            print("\n".join(show(start)))
