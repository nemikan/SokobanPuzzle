"""Rooms of any size: the solver takes each room's own size and restores the 16x9 default afterwards.

Run from the project root:  python prototype/tools/test_sizes.py
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import crate_solver  # noqa: E402
from crate_solver import solve  # noqa: E402


def big_room():
    rows = ["#" * 21] + ["#" + "." * 19 + "#" for _ in range(10)] + ["#" * 21]
    rows[5] = "#" + "." * 4 + "b" + "." * 14 + "#"
    rows[5] = rows[5][:19] + "p" + rows[5][20:]  # a plate at (19,5)
    rows[5] = "#" + "." * 3 + "b" + "." * 14 + "p#"
    return {"spawn": [1, 5], "rows": rows}


def main():
    results = []
    s = solve(big_room())
    results.append(("a 21x12 room is solved with its own size (%s moves)" % s["steps"], s["steps"] is not None))
    results.append(("the solver restores the 16x9 default afterwards", crate_solver.COLS == 16 and crate_solver.ROWS == 9))
    small = {"spawn": [1, 4], "rows": ["################", "#..............#", "#..............#", "#..............#",
                                         "#.bp...........#", "#..............#", "#..............#", "#..............#", "################"]}
    results.append(("a 16x9 room still solves after a 21x12 one", solve(small)["steps"] == 1))
    for name, ok in results:
        print(("ok   " if ok else "FAIL ") + name)
    print(f"{sum(ok for _, ok in results)}/{len(results)} checks passed")
    return 0 if all(ok for _, ok in results) else 1


if __name__ == "__main__":
    sys.exit(main())
