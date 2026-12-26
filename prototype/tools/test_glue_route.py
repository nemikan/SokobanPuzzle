"""Glue use one: the Workshop's north door leads to the Glue Gap (r12), which leads on to the Gatehouse.

A deep gap splits the room. Two crates stand in its column; only a fused crate (one glue charge) can
bridge the two deep cells. Proof: the north door is unreachable without glue and reachable with one charge.

Run from the project root:  python prototype/tools/test_glue_route.py
"""
import json
import sys
from collections import deque
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from crate_solver import COLS, DIRS, Layout, start_state, step  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
GOAL = (13, 1)  # the cell just inside the north door (13,0)


def reachable(room, goal=GOAL):
    lay = Layout(room)
    start = start_state(lay)
    letters = list(DIRS) + (["n", "s", "w", "e"] if lay.glue else [])
    seen = {start: None}
    queue = deque([start])
    while queue:
        s = queue.popleft()
        if s[0] % COLS == goal[0] and s[0] // COLS == goal[1]:
            path = []
            cur = s
            while seen[cur] is not None:
                prev, letter = seen[cur]
                path.append(letter)
                cur = prev
            return "".join(reversed(path))
        for letter in letters:
            res = step(lay, s, letter)
            if res is None:
                continue
            nxt = res[0]
            if nxt not in seen:
                seen[nxt] = (s, letter)
                queue.append(nxt)
    return None


def main():
    side = json.loads((ROOT / "side_rooms.json").read_text(encoding="utf-8"))
    room = dict(side["r12"])
    results = []
    no_glue = reachable(dict(room, glue=0))
    results.append(("the Glue Gap north door is unreachable without glue", no_glue is None))
    with_glue = reachable(dict(room, glue=1))
    results.append((f"the Glue Gap north door is reachable with one glue charge ({len(with_glue or '')} moves)",
                    with_glue is not None))
    # the Glue Cellar (r13): a chest past two deep cells, reached from the Glue Gap's west side
    cellar = side["r13"]
    results.append(("the Glue Cellar chest is unreachable without glue",
                    reachable(dict(cellar, glue=0), goal=(2, 5)) is None))
    results.append(("the Glue Cellar chest is reachable with one glue charge",
                    reachable(dict(cellar, glue=1), goal=(2, 5)) is not None))
    for name, ok in results:
        print(("ok   " if ok else "FAIL ") + name)
    print(f"{sum(ok for _, ok in results)}/{len(results)} checks passed")
    return 0 if all(ok for _, ok in results) else 1


if __name__ == "__main__":
    sys.exit(main())
