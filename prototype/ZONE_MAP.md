# Zone map (prototype)

The zone is eight screens, r0 to r7. This file describes the map as it is built now, the scarce parts,
which tool opens which obstacle, and the route to the ending for each choice. It is the plan for the
branching work; `prototype/game/INTERFACES.md` holds the contracts.

## Rooms and links

| Room | Name | Chest (item, panel) | Links (side: room) |
|---|---|---|---|
| r0 | Crate Hall | shaft, lights | E: r1 (gate, opens when r0's crates are on plates) |
| r1 | Storeroom | pyre, counter | W: r0 (gate), S: r2 (gate, opens when r1 is solved) |
| r2 | Switch Room | head, pipe rotation | N: r1 (gate), E: r3 (gate, opens when r2 is solved), S: r6 |
| r3 | Workshop | shaft, lights; workbench | W: r2, N: r4, E: r5, S: r6 |
| r4 | North Pass | rope, colour sequence | S: r3, E: r5, N: r7 (boulder) |
| r5 | East Thicket | pyre, switch rows | W: r3, N: r4, E: r7 (vines) |
| r6 | South Creek | pyre, lights; ice | N: r3, W: r2, S: r7 (log) |
| r7 | Gatehouse | pyre, colour sequence; bag board | S: r4, W: r5, N: r6, E: exit (bag door); shortcut door at (9,3) |

Gates ("g") open when the room they sit in is solved. Obstacles ("o", "v", "l") open with the right tool.
The bag door ("k") opens when the bag board is solved.

## Scarce parts (one run)

| Part | Count in the zone | Where |
|---|---|---|
| Wooden Shaft | 2 | r0 chest, r3 chest |
| Hardened Steel Head | 1 | r2 chest |
| Coiled Rope | 1 | r4 chest |
| Pyre Crystal | 4 | r1, r5, r6, r7 chests (not limited in the design) |
| Lodestone | 1 | second-door cache in r7 (shaft and rope touching in the bag) |

## What each tool opens

| Tool | Made from | Opens / does |
|---|---|---|
| Heavy Hammer | shaft + head | breaks the r4 boulder; a bag-board slot |
| Hand Saw | shaft + rope | cuts the r6 log; a bag-board slot |
| Precision Cutter | head + rope | clears the r5 vines; a bag-board slot |
| Fire-augmented Hand Saw | Hand Saw + pyre | also burns the r5 vines |
| Tether Hook | rope | clears the r6 log or the r5 vines |
| Rope Ladder | rope | clears the r4 boulder or the r6 log |
| Magnet Glove | lodestone | pulls a metal crate |
| Repulsor Badge | lodestone | pushes a metal crate |

The bag board takes only the three bag-board tools (hammer, saw, cutter). The bag door needs every
crafted bag-board tool in its slot.

## Choices and the route to the ending

Obstacles and the parts that open them:
- **r4 boulder:** Heavy Hammer (shaft + head) or Rope Ladder (rope).
- **r5 vines:** Precision Cutter (head + rope), Tether Hook (rope), or fire-augmented Hand Saw (shaft + rope + pyre).
- **r6 log:** Hand Saw (shaft + rope) or Tether Hook (rope).
- **r7 bag door:** every bag-board tool crafted must sit in its slot.

Every set of choices, with the route to the ending (E, the bag door):

1. **Hammer + Hand Saw (uses both shafts, the head, the rope):** boulder by hammer (r4), bag board takes hammer and saw. Ending: r4 → r7.
2. **Hammer + Tether (rope used by tether):** boulder by hammer (r4); tether clears vines (r5) or the log (r6). Bag board takes the hammer. Ending: r4 → r7.
3. **Hammer alone:** boulder by hammer (r4), bag board takes the hammer. Ending: r4 → r7.
4. **Hand Saw alone (shaft + rope):** log by saw (r6), bag board takes the saw. Ending: r6 → r7.
5. **Precision Cutter alone (head + rope):** vines by cutter (r5); the boulder needs a hammer or a ladder, and both are gone (head and rope are spent). So the route is r5 → r7 only, which is still a route. Bag board takes the cutter. Ending: r5 → r7.
6. **Tether + Ladder:** impossible, both need the one rope.
7. **Hand Saw + Cutter:** impossible, both need the one rope.
8. **Hammer + Cutter:** impossible, both need the one head.

Checked on paper: no set of choices leaves the ending unreachable. The worst case is choice 5, where the
boulder route is lost but the vine route stays. The route through the second door (r7 shortcut at (9,3))
is optional and needs a shaft and a rope touching in the bag. The ending never depends on it.

## Still to build, in order

1. Metal crate with solver support (the solver reads 'm' as a metal crate).
2. Rolling-log room (a room that uses the log, which exists in the game and solver).
3. Side area one: opened only by a specific tool (proposed: a Repulsor Badge pushes a metal crate off a
   switch to open a cache with a reward worth choosing for).
4. Side area two: opened only by a different specific tool (proposed: a Magnet Glove pulls a metal crate
   across a gap to reach a second cache).
5. One early obstacle that comes back later (proposed: an r2 gate that a later tool, the Rope Ladder, opens
   from the other side).
6. Check over every combination, including a full bag and dropped items.

The side areas must not be needed for the ending; the paper check above is repeated for each new piece.

## Side areas (optional, not needed for the ending)

Hand-made rooms live in `side_rooms.json` and are linked in `LINKS` in zone.gd. The main route above never
enters them.

| Room | Name | Entered from | What it needs | Reward |
|---|---|---|---|---|
| r8 | Log Gap | r5 south edge | A two-cell log drops into a two-cell pit gap, then one crate goes onto the plate. The log is the only way, because one crate fills only one pit. | Chest: Pyre Crystal |
| r9 | Metal Cache | r4 west edge | The Repulsor Badge pushes the metal crate onto the side plate, which opens the inner gate. Hand pushes do not move metal crates. | Chest: Pyre Crystal (reward still to decide) |

The log piece can be pushed by the player or a crate, like any block (see INTERFACES.md). Side area two (Magnet Glove) is still to build.

Metal crates cannot be pushed by hand, by the player or a crate. Only the Magnet Glove and the Repulsor Badge move them (zone.gd `_move`, crate_solver.py treats 'm' as a solid cell).
