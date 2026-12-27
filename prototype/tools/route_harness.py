"""Crafting route check: can every set of choices still reach the ending?

Models the economy, not the rooms: parts held, tools made, and which chests and doors those tools open. It reads the
recipes from items.json and the chest contents from the room files, so it follows the game when either changes.

Opening a chest never hurts, so the check opens every chest it can before each choice. What is left is which tools get
made, in which order. The question is: from every state a player can get into, is the ending still reachable?

Ways into r7 (the Gatehouse), each open for good once passed: see INTO_GATEHOUSE.
Ending of zone 1: be in r7 and own a bag-board tool (hammer, saw or cutter). The Valve Hall (r17) then has three ways on.

Saves from version 1, with its own recipes and chests, are checked too: every state an old game could be in is given
what save_game.gd adds on loading, and must still be able to finish.

Run from the project root:  python prototype/tools/route_harness.py
"""
import json
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RECIPES = {r["out"]: Counter(r["ins"]) for r in json.loads((ROOT / "items.json").read_text(encoding="utf-8"))["recipes"]}
CHESTS = {}
for name in ("rooms.json", "side_rooms.json", "wild_rooms.json"):
    for rid, room in json.loads((ROOT / name).read_text(encoding="utf-8")).items():
        if room["chest"].get("item"):
            CHESTS[rid] = [room["chest"]["item"], *room["chest"].get("also", [])]
BAG_TOOLS = {"hammer", "saw", "cutter"}
# any one of these opens a way into the Gatehouse: the boulder, the vines, the log, the Oil Arch, the Glue Gap
INTO_GATEHOUSE = {"hammer", "ladder", "repulsor", "cutter", "tether", "torch", "saw", "oil", "glue"}
# the far side of the forest: over the river, through the thicket, or round by way of the Gatehouse
OVER = INTO_GATEHOUSE | {"torch"}
CHEST_TOOL = {"r9": "repulsor", "r10": "magnet", "r13": "glue", "r14": "gale"}
VALVE_HALL = {"hammer", "ladder", "saw", "tether", "cutter", "torch"}

V1_RECIPES = {"hammer": ("shaft", "head"), "saw": ("shaft", "rope"), "cutter": ("head", "rope"), "tether": ("rope",), "ladder": ("rope",),
              "magnet": ("lodestone",), "repulsor": ("lodestone",), "oil": ("resin",), "glue": ("resin",), "gale": ("shaft", "pyre")}
V1_CHESTS = {"r0": "shaft", "r1": "lodestone", "r2": "head", "r3": "shaft", "r4": "rope", "r5": "pyre", "r6": "resin", "r7": "pyre",
             "r8": "pyre", "r9": "head", "r10": "rope", "r13": "pyre", "r14": "pyre"}


def in_reach(rid, tools, forest=True):
    if rid == "r7":
        return bool(tools & INTO_GATEHOUSE)
    if forest and rid in ("r4", "r5", "r8", "r9", "q1", "h1", "e1") and not tools & OVER:
        return False
    return rid not in CHEST_TOOL or CHEST_TOOL[rid] in tools


def collect(parts, tools, taken):
    parts, taken = Counter(parts), set(taken)
    for rid, items in CHESTS.items():
        if rid not in taken and in_reach(rid, tools):
            taken.add(rid)
            parts.update(items)
    return parts, taken


def key(parts, tools, taken):
    return frozenset((+parts).items()), frozenset(tools), frozenset(taken)


def after(state):
    """Every state one craft away, with each chest that is now in reach opened."""
    parts, tools, taken = Counter(dict(state[0])), state[1], state[2]
    for out, ins in RECIPES.items():
        if out not in tools and all(parts[i] >= n for i, n in ins.items()):
            more = tools | {out}
            yield key(*collect(parts - ins, more, taken)[:1], more, collect(parts - ins, more, taken)[1])


def won(state):
    return bool(state[1] & INTO_GATEHOUSE and state[1] & BAG_TOOLS)


def dead_ends(starts):
    """All states reachable from the starts, and those with no way left to the ending."""
    nexts, todo = {}, list(starts)
    while todo:
        s = todo.pop()
        if s not in nexts:
            nexts[s] = list(after(s))
            todo += nexts[s]
    # a craft only ever adds a tool, so states with more tools are settled first
    good = set()
    for s in sorted(nexts, key=lambda s: -len(s[1])):
        if won(s) or any(n in good for n in nexts[s]):
            good.add(s)
    return nexts, [s for s in nexts if s not in good]


def v1_states():
    """Every state of a version 1 game, as (parts, tools, opened chests)."""
    first = (frozenset(), frozenset(), frozenset())
    seen, todo = {first}, [first]
    while todo:
        items, tools, taken = todo.pop()
        parts, out = Counter(dict(items)), []
        for rid, item in V1_CHESTS.items():
            if rid not in taken and in_reach(rid, tools, forest=False):
                out.append((parts + Counter([item]), tools, taken | {rid}))
        for tool, ins in V1_RECIPES.items():
            if tool not in tools and all(parts[i] >= n for i, n in Counter(ins).items()):
                out.append((parts - Counter(ins), tools | {tool}, taken))
        for p, t, c in out:
            s = (frozenset(p.items()), t, c)
            if s not in seen:
                seen.add(s)
                todo.append(s)
    return seen


def main():
    bad = 0
    states, dead = dead_ends([key(*collect({}, set(), set())[:1], set(), collect({}, set(), set())[1])])
    print(f"new game: {len(states)} states, {len(dead)} dead ends")
    old = set()
    for items, tools, taken in v1_states():
        parts = Counter(dict(items))
        for rid in taken:
            extra = list(CHESTS[rid])
            if V1_CHESTS[rid] in extra:
                extra.remove(V1_CHESTS[rid])
            parts.update(extra)
        parts, now = collect(parts, tools, taken)
        # opened chests are all alike from here on, so states that differ only in how they got there are one
        old.add(key(parts, tools, now))
    more, dead_old = dead_ends(old)
    print(f"version 1 saves: {len(old)} starting states, {len(more)} states, {len(dead_old)} dead ends")
    stuck = [s for s in {**states, **more} if won(s) and not s[1] & VALVE_HALL]
    for what, found in (("DEAD END", dead), ("DEAD END IN AN OLD SAVE", dead_old), ("STUCK IN THE VALVE HALL", stuck)):
        bad += len(found)
        for s in found[:5]:
            print(f"{what}: parts {dict(s[0])}, tools {sorted(s[1])}")
    if not bad:
        print("every reachable state can still reach the ending, and every one that enters zone 2 can cross the Valve Hall")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
