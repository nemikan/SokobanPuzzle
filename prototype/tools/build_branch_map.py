#!/usr/bin/env python3
"""Build the branching map from the game's own room, recipe and tool data.

Writes two generated files (edit the sources, then run this again):
  prototype/branch_map/branch_map.json   rooms, links, parts, tools, build sets and checks
  prototype/branch_map/branch_map.html   a tree view drawn from that data; open it in any browser

Sources read: rooms.json, side_rooms.json, zone.gd (LINKS, RECIPES, ITEM_NAMES, USE_TOOLS, TOOLS,
DOOR2_CELL), game/tools.gd (TILE_FOR, EXTRA_TILES and the fire-augmented saw rule), ZONE_MAP.md (its
chest column is checked against the room data).

Run from the project root:  python3 prototype/tools/build_branch_map.py
"""
import itertools
import json
import os
import re
from collections import deque
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
PROTO = os.path.dirname(HERE)
OUT_DIR = os.path.join(PROTO, "branch_map")
TEMPLATE = os.path.join(HERE, "branch_map_template.html")

DIR_NAME = {"N": "north", "S": "south", "E": "east", "W": "west"}
OPPOSITE = {"N": "S", "S": "N", "E": "W", "W": "E"}
TILE_NAME = {"o": "boulder", "l": "fallen log", "v": "vines"}
UNLIMITED = {"pyre"}  # the Pyre Crystal is not a scarce part (ZONE_MAP)
DOOR_SUPPLY = {"lodestone": 1}  # the second-door arrangement latches one lodestone


def read(rel):
    with open(os.path.join(PROTO, rel), encoding="utf-8") as f:
        return f.read()


def between(src, start, end):
    i = src.index(start)
    return src[i:src.index(end, i)]


# ---------- read the game data ----------

zone = read("zone.gd")
tools_gd = read(os.path.join("game", "tools.gd"))
zone_map = read("ZONE_MAP.md")
main_rooms = json.loads(read("rooms.json"))
side_rooms = json.loads(read("side_rooms.json"))

links_src = between(zone, "const LINKS := [", "\n]\n")
LINKS = []
for m in re.finditer(r'\["(r\d+)", "([NSEW])", "((?:r\d+)?)", "([NSEW]?)", "([^"]+)"\]', links_src):
    LINKS.append({"a": m.group(1), "da": m.group(2), "b": m.group(3), "db": m.group(4), "blocker": m.group(5)})

ITEM_NAMES = dict(re.findall(r'"(\w+)": "([^"]+)"', between(zone, "const ITEM_NAMES := {", "}")))
USE_TOOLS = re.findall(r'"(\w+)"', re.search(r"const USE_TOOLS := \[([^\]]*)\]", zone).group(1))
BAG_TOOLS = re.findall(r'"(\w+)"', re.search(r"const TOOLS := \[([^\]]*)\]", zone).group(1))
DOOR2 = re.search(r'DOOR2_CELL := \{"(r\d+)": Vector2i\((\d+), (\d+)\)\}', zone)

RECIPE = {}  # tool -> parts (the plain craft)
AUG_RECIPE = None  # parts of the augment (the Hand Saw plus a Pyre Crystal)
recipe_src = between(zone, "const RECIPES := [", "\n]\n")
for m in re.finditer(r'\{"out": "(\w+)", "ins": \[([^\]]*)\](, "augment": true)?', recipe_src):
    ins = re.findall(r'"(\w+)"', m.group(2))
    if m.group(3):
        AUG_RECIPE = (m.group(1), ins)
    else:
        RECIPE[m.group(1)] = ins

# which tiles each tool clears, from tools.gd
CLEARS = {t: set() for t in USE_TOOLS}
for tile, tool in re.findall(r'"(\w)": "(\w+)"', between(tools_gd, "const TILE_FOR := {", "}")):
    CLEARS[tool].add(tile)
for line in tools_gd.splitlines():
    if line.startswith("const EXTRA_TILES"):
        for tool, tiles in re.findall(r'"(\w+)": \[([^\]]*)\]', line):
            CLEARS[tool] |= set(re.findall(r'"(\w)"', tiles))
# the fire-augmented saw burns vines; check the rule is still the one this script models
assert 'tool == "saw" and saw_augmented and tile == "v"' in tools_gd, "tools.gd augment rule changed"
AUG_TILES = {"v"}
assert AUG_RECIPE and AUG_RECIPE[0] == "saw", "augment recipe changed"

# ---------- rooms ----------

ROOMS = {}
for side, data in ((False, main_rooms), (True, side_rooms)):
    for rid, d in data.items():
        ROOMS[rid] = {
            "id": rid,
            "name": d["name"],
            "side": side,
            "hint": d["hint"],
            "chest": d["chest"],
            "metal_crates": sum(row.count("m") for row in d["rows"]),
            "solved_in_data": d.get("solution") is not None,
        }
        # a side room names the tool it needs in its hint
        ROOMS[rid]["needs"] = [t for t in USE_TOOLS if ITEM_NAMES[t] in d["hint"]] if side else []

CHESTS = [{"room": rid, "item": r["chest"]["item"], "type": r["chest"]["type"], "side": r["side"],
           "needs": r["needs"][0] if r["needs"] else None} for rid, r in ROOMS.items()]

# ---------- supply ----------

MAIN_SUPPLY = Counter(c["item"] for c in CHESTS if not c["side"])
MAIN_SUPPLY.update(DOOR_SUPPLY)


def supply_with_side(tools):
    """Parts available if the side areas the chosen tools open are also visited."""
    s = Counter(MAIN_SUPPLY)
    for c in CHESTS:
        if c["side"] and (c["needs"] is None or c["needs"] in tools):
            s[c["item"]] += 1
    return s


def budget(tools, aug, supply):
    """Return the first part that runs short, or None when the crafts fit."""
    need = Counter()
    for t in tools:
        for p in RECIPE[t]:
            need[p] += 1
    if aug:
        need["pyre"] += 1
    for p, n in sorted(need.items()):
        if p not in UNLIMITED and n > supply.get(p, 0):
            return p
    return None


# the three ways into the Gatehouse (r7)
INTO_R7 = []
for l in LINKS:
    if "r7" in (l["a"], l["b"]) and l["blocker"] in "olv":
        assert l["b"] == "r7", "expected every obstacle into r7 to sit on the other room's side"
        INTO_R7.append({"room": l["a"], "dir": l["da"], "blocker": l["blocker"]})


def clears(tools, aug, tile):
    if any(tile in CLEARS[t] for t in tools):
        return True
    return aug and "saw" in tools and tile in AUG_TILES


def clearers_text(tile, tools=None):
    names = [ITEM_NAMES[t] for t in USE_TOOLS if tile in CLEARS[t]]
    if tile in AUG_TILES:
        names.append("fire-augmented " + ITEM_NAMES["saw"])
    return names


def routes_ok(tools, aug):
    return any(clears(tools, aug, r["blocker"]) for r in INTO_R7)


def feasible(tools, aug, supply):
    if aug and "saw" not in tools:
        return False
    return budget(tools, aug, supply) is None and routes_ok(tools, aug) and any(t in tools for t in BAG_TOOLS)


# ---------- build sets: every combination of tools and the augment ----------

BUILD_SETS = []
for k in range(len(USE_TOOLS) + 1):
    for combo in itertools.combinations(USE_TOOLS, k):
        tools = frozenset(combo)
        for aug in ([False, True] if "saw" in tools else [False]):
            main_ok = feasible(tools, aug, MAIN_SUPPLY)
            side_ok = feasible(tools, aug, supply_with_side(tools))
            if not (main_ok or side_ok):
                continue
            supply = MAIN_SUPPLY if main_ok else supply_with_side(tools)
            closes = []
            for y in USE_TOOLS:
                if y in tools:
                    continue
                short = budget(tools | {y}, aug, supply)
                if short is not None:
                    closes.append({"tool": ITEM_NAMES[y], "short": ITEM_NAMES.get(short, short)})
            ways = []
            for r in INTO_R7:
                ok = [ITEM_NAMES[t] for t in USE_TOOLS if t in tools and r["blocker"] in CLEARS[t]]
                if aug and "saw" in tools and r["blocker"] in AUG_TILES:
                    ok.append("fire-augmented " + ITEM_NAMES["saw"])
                if ok:
                    ways.append({"room": ROOMS[r["room"]]["name"], "dir": DIR_NAME[r["dir"]],
                                 "blocker": TILE_NAME[r["blocker"]], "by": ok})
            BUILD_SETS.append({
                "tools": [ITEM_NAMES[t] for t in USE_TOOLS if t in tools],
                "tool_ids": sorted(tools),
                "augment": aug,
                "main_route": main_ok,
                "with_side_areas": side_ok,
                "ways_into_gatehouse": ways,
                "closes_off": closes,
            })

# ---------- tree of what the ending needs ----------

def part_node(p):
    kids = []
    for c in CHESTS:
        if c["item"] == p:
            detail = None
            if c["side"] and c["needs"]:
                detail = f"opened by the {ITEM_NAMES[c['needs']]}"
            kids.append({"label": f"{ROOMS[c['room']]['name']} chest, {c['type'].replace('_', ' ')}",
                         "side": c["side"], "detail": detail})
    if p == "lodestone":
        kids.append({"label": "second-door arrangement: a shaft and a rope touching in the bag (latched once)"})
    return {"label": ITEM_NAMES[p], "kind": "OR", "children": kids}


def closes_for_tool(t):
    out = []
    for y in USE_TOOLS:
        if y != t and budget({t, y}, False, MAIN_SUPPLY) is not None:
            out.append(ITEM_NAMES[y])
    return out


def tool_node(t):
    parts = RECIPE[t]
    detail = " + ".join(ITEM_NAMES[p] for p in parts)
    closes = closes_for_tool(t)
    if closes:
        detail += ". Closes off with main-route parts: " + ", ".join(closes)
    return {"label": ITEM_NAMES[t], "kind": "AND", "detail": detail,
            "children": [part_node(p) for p in parts]}


def aug_node():
    return {"label": "Fire-augmented " + ITEM_NAMES["saw"], "kind": "AND",
            "detail": f"{ITEM_NAMES['saw']} + {ITEM_NAMES['pyre']} (the augment is permanent, at the workbench, or while they touch in the bag)",
            "children": [tool_node("saw"), part_node("pyre")]}


obstacle_nodes = []
for r in INTO_R7:
    kids = [tool_node(t) for t in USE_TOOLS if r["blocker"] in CLEARS[t]]
    if r["blocker"] in AUG_TILES:
        kids.append(aug_node())
    obstacle_nodes.append({"label": f"{ROOMS[r['room']]['name']} ({DIR_NAME[r['dir']]} side): {TILE_NAME[r['blocker']]}",
                           "kind": "OR", "children": kids})

ENDING = {
    "label": "Ending: the east bag door of the Gatehouse",
    "kind": "AND",
    "children": [
        {"label": "Reach the Gatehouse", "kind": "OR", "children": obstacle_nodes},
        {"label": "Solve the Gatehouse crates. The bag board stays locked until they are solved.",
         "children": []},
        {"label": "Hold a bag-board tool and fit it in its slot", "kind": "OR",
         "children": [tool_node(t) for t in BAG_TOOLS]},
    ],
}

# ---------- tree of the map from the start room ----------

ADJ = {}
for l in LINKS:
    ADJ.setdefault(l["a"], []).append((l["da"], l["b"], l["db"], l["blocker"]))
    if l["b"]:
        ADJ.setdefault(l["b"], []).append((l["db"], l["a"], l["da"], "."))


def gap_text(room, blk):
    if blk == ".":
        return "open"
    if blk == "g":
        return f"gate, opens when {ROOMS[room]['name']} is solved"
    if blk == "k":
        return "bag door, opens when the bag board fits"
    return f"{TILE_NAME[blk]}: " + " or ".join(clearers_text(blk))


def room_node(rid):
    r = ROOMS[rid]
    chest = f"chest: {ITEM_NAMES[r['chest']['item']]} ({r['chest']['type'].replace('_', ' ')})"
    needs = f". Opened by: {ITEM_NAMES[r['needs'][0]]}" if r["side"] and r["needs"] else ""
    return {"label": r["name"], "side": r["side"], "detail": chest + needs, "children": []}


# a breadth-first tree: each room hangs under the first route that reaches it, so the depth is the fewest gates
nodes = {"r0": room_node("r0")}
parent = {"r0": None}
seen_edges = set()
queue = deque(["r0"])
while queue:
    rid = queue.popleft()
    for d, other, odir, blk in ADJ.get(rid, []):
        if not other or other == parent[rid]:
            continue
        label = f"{DIR_NAME[d]}: {gap_text(rid, blk)}"
        if other in nodes:
            edge = frozenset([rid, other])
            if edge in seen_edges:
                continue
            seen_edges.add(edge)
            nodes[rid]["children"].append({"label": label, "children": [
                {"label": f"also linked to {ROOMS[other]['name']} (shown above)", "children": []}]})
        else:
            nodes[other] = room_node(other)
            parent[other] = rid
            seen_edges.add(frozenset([rid, other]))
            nodes[rid]["children"].append({"label": label, "children": [nodes[other]]})
            queue.append(other)

MAP_TREE = nodes["r0"]
unreached = sorted(set(ROOMS) - set(nodes))
assert not unreached, f"rooms not reached from r0: {unreached}"

# ---------- checks ----------

CHECKS = []
# 1. a room hint names a part that is not its chest item
PART_IDS = ("shaft", "head", "rope", "pyre", "lodestone")
for rid, r in ROOMS.items():
    for p in PART_IDS:
        if ITEM_NAMES[p] in r["hint"] and p != r["chest"]["item"]:
            CHECKS.append({"level": "warn", "text": f"{r['name']}: the hint says {ITEM_NAMES[p]}, but the chest "
                           f"gives {ITEM_NAMES[r['chest']['item']]} (rooms data). Fix the hint text."})

# 2. ZONE_MAP's chest column matches the room data
room_table = between(zone_map, "## Rooms and links", "## Scarce parts")
for line in room_table.splitlines():
    m = re.match(r"\|\s*(r\d+)\s*\|[^|]*\|\s*([^|]*)\|", line)
    if not m:
        continue
    rid, cell = m.group(1), m.group(2).lower()
    if rid in ROOMS:
        item = ROOMS[rid]["chest"]["item"]
        if item not in re.findall(r"[a-z]+", cell):
            CHECKS.append({"level": "warn", "text": f"ZONE_MAP lists {ROOMS[rid]['name']}'s chest as '{m.group(2).strip()}', "
                           f"but the room data gives {item}."})
CHECKS.append({"level": "ok", "text": "ZONE_MAP's room table (chest column) was checked against the room data."})

# 3. every room has a crate solution
for rid, r in ROOMS.items():
    if not r["solved_in_data"]:
        CHECKS.append({"level": "warn", "text": f"{r['name']} has no crate solution in its data."})

# 4. notes checked by hand against the code, with evidence
CHECKS += [
    {"level": "warn", "text": "ZONE_MAP's 'Still to build' is out of date. Metal crates exist (East Thicket has one, and the "
     "Metal Cache and Pit Pull use them), the rolling-log room is the Log Gap, and side areas one and two are the Metal "
     "Cache and Pit Pull. Only item 5 (the Switch Room gate that a Rope Ladder opens later) and item 6 (the full check) "
     "are still unbuilt."},
    {"level": "warn", "text": "ZONE_MAP says the lodestone sits in a cache behind the second door in the Gatehouse. In zone.gd, "
     "_check_gate2 adds it to the bag as soon as a shaft and a rope touch, from any room, and the door opens the same "
     "way. The harness (route_harness.py) waits until the Gatehouse is entered. The harness is stricter, so it still holds, but the "
     "wording should say the lodestone comes from the arrangement."},
    {"level": "warn", "text": "The 'impossible' choices in ZONE_MAP (Tether + Ladder, Hand Saw + Cutter, Hammer + Cutter) "
     "hold only with the main-route parts. The side areas give a second head (Metal Cache) and a second rope (Pit Pull), so with "
     "them these pairs can be made. The build sets below show both cases."},
    {"level": "warn", "text": "ZONE_MAP's route list does not mention that the bag board needs the Gatehouse crates solved "
     "(zone.gd _interact: 'The bag board is locked. Solve this room's crate first.'). It is still solvable, since "
     "rooms.json has a solution for the Gatehouse."},
]

# ---------- data for the drawn view ----------

GATE = "r7"
assert all(r["room"] for r in INTO_R7) and all(l["b"] == GATE for l in LINKS if GATE in (l["a"], l["b"]) and l["blocker"] in "olv")
main_order = [rid for rid in nodes if not ROOMS[rid]["side"]]
side_order = [rid for rid in nodes if ROOMS[rid]["side"]]
GRAPH = {
    "start_room": "r0",
    "gate_room": GATE,
    "rooms": [{"id": rid, "name": ROOMS[rid]["name"], "side": ROOMS[rid]["side"],
               "part": ROOMS[rid]["chest"]["item"], "chest_type": ROOMS[rid]["chest"]["type"].replace("_", " "),
               "needs": ROOMS[rid]["needs"][0] if ROOMS[rid]["needs"] else None}
              for rid in main_order + side_order],
    "parts": [{"id": p, "name": ITEM_NAMES[p], "supply": MAIN_SUPPLY.get(p, 0)} for p in PART_IDS],
    "tools": [{"id": t, "name": ITEM_NAMES[t], "recipe": RECIPE[t], "bag": t in BAG_TOOLS} for t in USE_TOOLS],
    "obstacles": [{"id": f"{r['room']}-{r['blocker']}", "name": TILE_NAME[r["blocker"]].capitalize(),
                   "room": r["room"], "room_name": ROOMS[r["room"]]["name"], "dir": DIR_NAME[r["dir"]],
                   "clearers": [t for t in USE_TOOLS if r["blocker"] in CLEARS[t]],
                   "aug": r["blocker"] in AUG_TILES} for r in INTO_R7],
    "bag_tools": BAG_TOOLS,
    "aug_part": "pyre",
    "aug_tool": "saw",
}

# ---------- write ----------

data = {
    "generated_by": "prototype/tools/build_branch_map.py",
    "note": "Generated from the game data. Edit the sources, then run the script again.",
    "parts": {p: {"name": ITEM_NAMES[p], "main_supply": MAIN_SUPPLY.get(p, 0),
                  "sources": [c["room"] for c in CHESTS if c["item"] == p]} for p in ITEM_NAMES
              if p in ("shaft", "head", "rope", "pyre", "lodestone")},
    "tools": {t: {"name": ITEM_NAMES[t], "recipe": [ITEM_NAMES[p] for p in RECIPE[t]],
                  "clears": [TILE_NAME.get(x, x) for x in sorted(CLEARS[t])],
                  "closes_off": closes_for_tool(t)} for t in USE_TOOLS},
    "rooms": ROOMS,
    "links": LINKS,
    "ending": ENDING,
    "map": MAP_TREE,
    "build_sets": BUILD_SETS,
    "checks": CHECKS,
    "graph": GRAPH,
}

os.makedirs(OUT_DIR, exist_ok=True)
json_text = json.dumps(data, indent=2, ensure_ascii=False)
with open(os.path.join(OUT_DIR, "branch_map.json"), "w", encoding="utf-8") as f:
    f.write(json_text + "\n")

with open(TEMPLATE, encoding="utf-8") as f:
    html = f.read()
assert "/*DATA*/" in html
payload = json_text.replace("</", "<\\/")
with open(os.path.join(OUT_DIR, "branch_map.html"), "w", encoding="utf-8") as f:
    f.write(html.replace("/*DATA*/", payload))

ok_sets = sum(1 for s in BUILD_SETS if s["main_route"])
print(f"build sets: {len(BUILD_SETS)} ({ok_sets} on the main route alone)")
print(f"checks: {sum(1 for c in CHECKS if c['level'] == 'warn')} warnings")
for c in CHECKS:
    print(" ", c["level"], c["text"][:140])
