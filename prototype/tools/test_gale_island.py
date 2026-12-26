"""Gust Island (r14, side_rooms.json): a crate on an island the deep gaps cut off, moved onto a plate by two gusts.

Proof: unsolvable with no charge or one charge, solvable with two. Run from the project root:
  python prototype/tools/test_gale_island.py
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from crate_solver import solve  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent


def main():
    r = json.loads((ROOT / "side_rooms.json").read_text(encoding="utf-8"))["r14"]
    results = []
    for gale in (0, 1):
        s = solve({"spawn": r["spawn"], "rows": r["rows"], "gale": gale, "glue": 0})
        results.append((f"Gust Island is unsolvable with {gale} gust charge(s)", s["steps"] is None))
    s = solve({"spawn": r["spawn"], "rows": r["rows"], "gale": 2, "glue": 0})
    results.append((f"Gust Island is solvable with two gusts ({s['steps']} moves: {s['path']})", s["steps"] is not None and s["path"] == "SSSRSSSEEEEU"))
    for name, ok in results:
        print(("ok   " if ok else "FAIL ") + name)
    print(f"{sum(ok for _, ok in results)}/{len(results)} checks passed")
    return 0 if all(ok for _, ok in results) else 1


if __name__ == "__main__":
    sys.exit(main())
