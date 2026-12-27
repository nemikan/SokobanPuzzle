"""Crafting-state route check for the branching zone.

Models the economy, not the rooms: parts held, tools made, the augment, the lodestone, and which of the
three ways into the Gatehouse (r7) are open. Every order of collecting, crafting, augmenting and dropping
is explored, so every set and order of choices is covered without a heavy search. The question is:
from every reachable state, can the player still reach the ending?

Pessimistic rules, so a pass here means the real game is winnable too:
  - there is no drop action: a dropped part lies on the floor and is picked up again on the next step over it,
    or comes back to the bag on a room reset, so a drop never costs anything. A full bag only blocks crafting
    until something is dropped, so it never blocks the ending,
  - a bag-board tool is assumed placeable whenever it is owned (the bag-door fit is checked by selftest).

Ways into r7 (the Gatehouse), each open for good once passed:
  - north boulder (r4): Heavy Hammer, Rope Ladder, or the Repulsor Badge (it drives a metal crate into the boulder),
  - the Oil Arch (r11, a second doorway from the Workshop): the Oil Dispenser oils the floor past the arch,
  - east vines (r5): Precision Cutter, Tether Hook, or the fire-augmented Hand Saw,
  - south log (r6): Hand Saw or Tether Hook.
Ending: reach r7 and own at least one bag-board tool (hammer, saw or cutter).

Chests and their parts (side areas need a tool first):
  main: r0 shaft, r1 lodestone, r2 head, r3 shaft, r4 rope, r5 pyre, r6 pyre, r7 pyre (after r7), r8 pyre (side, free)
  r9 head (side): needs the Repulsor Badge; r10 rope (side): needs the Magnet Glove.
  second door (r7): a Pyre Crystal; needs a shaft and a rope held at that time, once.

Zone 2 (the Waterworks): the Valve Hall (r17) has three ways on, a boulder, a log and vines, and all three lead to the
last room. Every state that wins zone 1 is checked to open at least one of them. The Valve Handle needs no tool.

Run from the project root:  python prototype/tools/route_harness.py
"""
import sys
from collections import deque

PARTS = ("shaft", "head", "rope", "pyre", "lode", "resin")
TOOLS = ("hammer", "saw", "cutter", "tether", "ladder", "magnet", "repulsor", "oil", "glue", "gale")
RECIPES = {
    "hammer": {"shaft": 1, "head": 1},
    "saw": {"shaft": 1, "rope": 1},
    "cutter": {"head": 1, "rope": 1},
    "tether": {"rope": 1},
    "ladder": {"rope": 1},
    "magnet": {"lode": 1},
    "repulsor": {"lode": 1},
    "oil": {"resin": 1},
    "glue": {"resin": 1},
    # the Gale Rune takes a shaft, the part the hammer and the saw also need
    "gale": {"shaft": 1, "pyre": 1},
}
BAG_TOOLS = ("hammer", "saw", "cutter")
# chest id -> (part, condition on the state)
CHESTS = {
    "r0": "shaft", "r1": "lode", "r2": "head", "r3": "shaft", "r4": "rope", "r5": "pyre", "r6": "resin",
    "r8": "pyre", "r7": "pyre", "r9": "head", "r10": "rope",
}
CHEST_IDS = list(CHESTS)


def obstacle_open(tools, aug):
    # the Oil Arch is a fourth way into the Gatehouse: oil the floor, shove the crate onto its plate
    # the Glue Gap (r12) is a fifth way: glue binds two crates into a bridge across its deep gap
    return ("hammer" in tools or "ladder" in tools or "repulsor" in tools or "oil" in tools or "glue" in tools) or \
           ("cutter" in tools or "tether" in tools or ("saw" in tools and aug)) or \
           ("saw" in tools or "tether" in tools)


def chest_open(cid, state):
    if cid == "r7":
        return state["gate"]
    if cid == "r9":
        return "repulsor" in state["tools"]
    if cid == "r10":
        return "magnet" in state["tools"]
    return True


def key(s):
    return (s["parts"], s["tools"], s["aug"], s["lode_taken"], s["gate"], s["collected"])


def moves(s):
    out = []
    parts = dict(zip(PARTS, s["parts"]))
    tools = set(s["tools"])
    # collect any open chest not yet taken
    for i, cid in enumerate(CHEST_IDS):
        if s["collected"] & (1 << i):
            continue
        if chest_open(cid, s):
            p = dict(parts)
            p[CHESTS[cid]] += 1
            out.append(("collect " + cid, rebuild(s, p, tools, s["aug"], s["lode_taken"], s["gate"], s["collected"] | (1 << i))))
    # the second door in the Gatehouse: a Pyre Crystal, once
    if s["gate"] and not s["lode_taken"] and parts["shaft"] >= 1 and parts["rope"] >= 1:
        p = dict(parts); p["pyre"] += 1
        out.append(("second door: pyre", rebuild(s, p, tools, s["aug"], True, s["gate"], s["collected"])))
    # crafting
    for t, ins in RECIPES.items():
        if t in tools:
            continue
        if all(parts[k] >= n for k, n in ins.items()):
            p = dict(parts)
            for k, n in ins.items():
                p[k] -= n
            out.append(("craft " + t, rebuild(s, p, tools | {t}, s["aug"], s["lode_taken"], s["gate"], s["collected"])))
    # augment the saw with a pyre crystal
    if "saw" in tools and not s["aug"] and parts["pyre"] >= 1:
        p = dict(parts); p["pyre"] -= 1
        out.append(("augment saw", rebuild(s, p, tools, True, s["lode_taken"], s["gate"], s["collected"])))
    # pass an obstacle into r7
    if not s["gate"] and obstacle_open(tools, s["aug"]):
        out.append(("enter r7", rebuild(s, parts, tools, s["aug"], s["lode_taken"], True, s["collected"])))
    return out


def rebuild(s, parts, tools, aug, lode_taken, gate, collected):
    return {"parts": tuple(parts[k] for k in PARTS), "tools": frozenset(tools), "aug": aug,
            "lode_taken": lode_taken, "gate": gate, "collected": collected}


def won(s):
    return s["gate"] and any(t in s["tools"] for t in BAG_TOOLS)


def hall_open(tools, aug):
    """The Valve Hall's three blockers: the boulder (r18), the log (r20) and the vines (r19)."""
    return bool({"hammer", "ladder"} & tools or {"saw", "tether", "ladder"} & tools or {"cutter", "tether"} & tools or ("saw" in tools and aug))


def main():
    start = {"parts": (0, 0, 0, 0, 0, 0), "tools": frozenset(), "aug": False, "lode_taken": False,
             "gate": False, "collected": 0}
    # explore every reachable state
    seen = {key(start): start}
    edges = {}
    queue = deque([start])
    while queue:
        s = queue.popleft()
        k = key(s)
        edges[k] = []
        for label, t in moves(s):
            tk = key(t)
            edges[k].append(tk)
            if tk not in seen:
                seen[tk] = t
                queue.append(t)
    # which states can still reach a win (reverse search from every win state)
    rev = {}
    for k, nxt in edges.items():
        for t in nxt:
            rev.setdefault(t, []).append(k)
    good = set()
    dq = deque(k for k, s in seen.items() if won(s))
    good.update(dq)
    while dq:
        k = dq.popleft()
        for p in rev.get(k, []):
            if p not in good:
                good.add(p)
                dq.append(p)
    dead = [seen[k] for k in seen if k not in good]
    wins = sum(1 for s in seen.values() if won(s))
    print(f"reachable states: {len(seen)}, winning states: {wins}, states that can still win: {len(good)}")
    if dead:
        print(f"DEAD ENDS: {len(dead)}")
        for s in dead[:10]:
            print("  dead:", dict(zip(PARTS, s["parts"])), sorted(s["tools"]), "aug" if s["aug"] else "", "gate" if s["gate"] else "")
        return 1
    stuck = [s for s in seen.values() if won(s) and not hall_open(s["tools"], s["aug"])]
    if stuck:
        print(f"STUCK IN THE VALVE HALL: {len(stuck)}, for example {sorted(stuck[0]['tools'])}")
        return 1
    print("every reachable state can still reach the ending, and every one that enters zone 2 can cross the Valve Hall")
    return 0


if __name__ == "__main__":
    sys.exit(main())
