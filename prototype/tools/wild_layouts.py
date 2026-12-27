"""The outdoor areas: big maps with a camera. Checks them and writes wild_rooms.json.

Letters on top of those in game/INTERFACES.md:
  #  dense wood, nobody gets in      %  the keep's outer wall      t  a tree an axe can fell      r  dry brambles, which burn
  c  a cliff face a rope ladder can hang on      y  a post a grapple can bite
The rules for these are in game/wild.gd. The crate puzzles here are proven by the same solver as the rooms, with trees,
brambles, cliffs and posts as walls. The crossings are played through the real game in the selftest (wild_checks).
Run from the project root:  python prototype/tools/wild_layouts.py
"""
import json

from build_rooms import ROOT, chest_items, make_panel, solve_jobs

WILD = {
    "f1": {
        "name": "Riverbend", "biome": "forest", "spawn": [19, 22],
        "hint": "The river runs wide here. The trees along the bank are tall, and some lean over the water.",
        "goal": {"solve": False, "reach": [[5, 18]]},  # the chest's island, on floating crates
        "proofs": [("the chest's island is out of reach without its crates", {"solve": False, "reach": [[5, 18]]}, "b", False)],
        "rows": [
            "###################.####################",
            "#######....#####.....######......#######",
            "####.........##........##..........#####",
            "###....t........t...........t...........",
            "###.......t..........t...........t...###",
            "####...###.........#........#........###",
            "#####..###.y...###...t..#####cccc#######",
            "#~~~~~...~..~~~~......~~~~~##....#######",
            "~~~~~~~~~~~~~~~~~~~~~~~~~~~##....#######",
            "~~~~~~~~t~~~~~~~~~~~~~~~~~~##....#######",
            "~~~~~~~~~~~~~~~~~t~~~~~t~~~##....#######",
            "~~~~~~~~~~~..~~~~~~~~~~~~~~##....#######",
            "#.......t.......t.........t##....#######",
            "#................t.....t....#cccc#######",
            "#.b.b#..................t...#.....######",
            "#...~~..~~.......t................######",
            "#..~~~~~~......t....t.......t.....######",
            "#.~~.C.~~~........................######",
            "#.~~...~~~....#####.######..t....#######",
            "#.~~~~~~~.....%%%%%.%%%%%##.....########",
            "##..~~~~~~#...%%%%%.%%%%%###...#########",
            "#.....bb......%%%%%.%%%%%###############",
            "#............#%%%%%.%%%%%###############",
            "###################.####################",
        ],
    },
    "f2": {
        "name": "Briar Wood", "biome": "forest", "spawn": [1, 10],
        "hint": "Dry brambles as tall as a house. One spark would run through all of them, and whatever touches them.",
        "goal": {},
        "proofs": [("the heart of the thicket stays shut until every plate holds a crate", {"solve": False, "reach": [[19, 10]]}, "p", False)],
        "rows": [
            "##############################.#########",
            "######.....######rrrrr####.......#######",
            "####........####rrrrrrrr#.........######",
            "###..........#..rrrrrrrrr....t......####",
            "##..............rrtrrrrrr...........####",
            "#............#.rrrrrrrrrr......t.....###",
            "#...p..bb.##.#.#########..............##",
            "#.......#.#......v...............t....##",
            "#...b...#......#########..t...........##",
            "#......#...#...rrr#####rrr............##",
            "..................g..C#rrr..............",
            "#.#......b.#...rrr#####rrr............##",
            "#.##.#.#.....rrrrrrrrrrrrr....t.......##",
            "#..p........rrrrrrrrrrrrrr............##",
            "#.....p..#.prr.rrrrrtrrrr.......t....###",
            "#..............rrrrrrrrrr............###",
            "##...........#.#########.............###",
            "##....t.........o.....o........t.....###",
            "###..........#.#########............####",
            "####......####..rrrrrrrr#.........######",
            "#######.########rrrrrr#####....#########",
            "########################################",
        ],
    },
}


def main():
    out = {}
    for rid, room in WILD.items():
        rows = room["rows"]
        w = len(rows[0])
        for y, r in enumerate(rows):
            assert len(r) == w, f"{rid} row {y}: {len(r)} wide, not {w}: {r}"
        walls = str.maketrans("%trcyvo", "#######")
        plain = ["#" + r[1:-1].translate(walls) + "#" if 0 < y < len(rows) - 1 else "#" * w for y, r in enumerate(rows)]
        base = {"id": rid, "rows": plain, "spawn": room["spawn"], "pieces": [], "weight": 3, "max": 400000}
        res = solve_jobs([{**base, **room["goal"]}])[0]
        assert res["solved"], f"{rid}: no solution (states {res['states']}, gave up {res['limit']})"
        print(f"{rid} {room['name']}: solved, {len(res['path'])} keys, {res['actions']} pushes")
        for text, change, solid, want in room["proofs"]:
            left = [r.replace(solid, "." if solid == "b" else "p") for r in plain]
            r2 = solve_jobs([{**base, "rows": [r.replace("b", "#") for r in plain] if solid == "p" else left, **change}])[0]
            assert not r2["limit"] and r2["solved"] == want, f"{rid}: {text}"
            print("    proved:", text)
        out[rid] = {"name": room["name"], "biome": room["biome"], "spawn": room["spawn"], "hint": room["hint"], "rows": rows,
                    "solution": res["path"], "pushes": res["actions"], "chest": make_panel(rid), "pieces": [], "glue": 1, "gale": 1}
    (ROOT / "wild_rooms.json").write_text(json.dumps(out, indent=1), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
