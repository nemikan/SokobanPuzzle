# Zone map (prototype)

The zone is eight main rooms, r0 to r7, and seven side rooms, r8 to r14. This file describes the map as it is built now, the scarce parts,
which tool opens which obstacle, and the route to the ending for each choice. It is the plan for the
branching work; `prototype/game/INTERFACES.md` holds the contracts.

## Room sizes and puzzles

Every room is 21 by 12. Every layout is in `tools/room_layouts.py`; `tools/build_rooms.py` proves each one
and writes the room files. A doorway with no cell in LINKS sits in the middle of its side: (10,0), (10,11), (0,5), (20,5).

| Room | Puzzle | Pushes |
|---|---|---|
| r0 | A crate fills the pit, the next goes on a plate beyond it; then a crate on the switch lets another through the doorway beam | about 30 |
| r1 | Two stores, west (2 crates) and east (3 crates) | about 48 |
| r2 | West: a plate under a beam, so a crate has to hold the switch. East: three crates. The way south is always open | about 52 |
| r3 | Two crate corners below the corridors. The chest is behind an inner gate that opens when both are done | about 27 |
| r4 | West: a crate fills the pit, two go on plates. East: two crates. The chest is behind an inner gate | about 46 |
| r5 | West: three crates. East: two crates round the metal crate that plugs the corridor. The chest is behind an inner gate | about 56 |
| r6 | West: crates on ice. East: a crate fills one cell of the creek and another crosses to the south bank, where the chest and the south door are | about 53 |
| r7 | The beam from the east part crosses the west part: put a crate on the switch, place the west crates, then finish the east | about 59 |
| r8 | The log falls into the two pits, then two crates cross to the plates | 46 |
| r9 | Repulsor Badge: two metal crates and a wooden one on three plates open the gate; past it, metal crates clear the way to the chest | 44 |
| r10 | Three crates on plates open the gate; past it, the Magnet Glove pulls metal crates out of the way and into a pit | 54 |
| r11 | West: a crate under a low arch needs both charges of oil. East: three crates. Then the door to the Gatehouse opens | 30 |
| r12 | Two of three crates are lined up, glued, and wedged into the deep gap | 18 |
| r13 | East: crates on ice open the chest's gate. West: two glued crates bridge the gap before the chest. The way south is always open | 24 |
| r14 | West: three gusts put two island crates on their plates. East: three crates | 33 |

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
| r7 | Gatehouse | pyre, colour sequence; bag board | S: r4, W: r5, N: r6, E: exit (bag door); shortcut door at (11,9) |

Gates ("g") open when the room they sit in is solved. Obstacles ("o", "v", "l") open with the right tool.
The bag door ("k") opens when the bag board is solved.

## Whisperwood (f1 Riverbend, f2 Briar Wood)

Two outdoor areas, 40 cells wide, that wrap round the keep. The camera follows the player. The Workshop's north door leads to
Riverbend and its east door to Briar Wood; past the river is the North Pass (r4), past the thicket the East Thicket (r5), and the
far sides of the two areas meet, so there is a way round in either direction. Layouts and proofs: `tools/wild_layouts.py`. Rules
and drawing: `game/wild.gd`. Art: `tools/forest_art.py`.

| Area | Ways over (each tested both ways in `wild_checks`) | Chest |
|---|---|---|
| f1 | Axe: a bank tree that knocks over a tree on an islet (columns 17 and 23). Grapple: posts or trees within seven cells. Rope Ladder: up the cliff, along the ridge, down again | on an island in the pond, reached over floating crates |
| f2 | Torch: the southern brambles (the lobe by the chest is on its own). Hammer: two rocks in the gully. Sickle: the vines in the arch | in the heart of the thicket, behind a gate the four plates open |

A reset puts the player back where they came in, so nobody is stranded on the far side: the tool that led over leads back.
Vines, rock and logs, here and in every other room, open a mini-game (`game/obstacle_panel.gd`, boards from
`tools/obstacle_boards.py`). The Rope Ladder and the Torch still work on them directly.

Every chest is part of its room's puzzle: behind an inner gate, on ground the puzzle opens, or chained to the plates
(`"chained"` in room_layouts.py). build_rooms.py refuses a layout whose chest can be walked to at the start.

## The Quarry (q1) and Frost Hollow (h1)

A second way to the Waterworks, past the Gatehouse and its bag door: North Pass (r4, a doorway in its north-east corner), the
Quarry, Frost Hollow, and down into the Frozen Sluice (r20). Neither needs a tool. `tools/ring_layouts.py` searches for the maps and
stores three proven key strings for each: to the chest, on to the far door, and back from the far door (`ring_checks`).

| Area | The idea | Chest |
|---|---|---|
| q1 | Round boulders roll until something stops them. One has to jam in the cut to make a crossing | behind a rockfall that a rolling boulder smashes |
| h1 | The player slides on glare ice until something stops them | out on the ice |

## The Ember Caves (e1) and the look of the indoor rooms

The caves run under the Quarry and Frost Hollow, from the Quarry's near side to Frost Hollow's far shore, so they are a second way
past both. Crust breaks behind the player; five braziers have to be lit in one crossing, and then the gate to the chest and the far
door stays open for good (`collected["e1:gate"]`). From the far side the gate lifts by hand. `tools/ember_layouts.py` lays a winning
walk first, so every map can be solved, and keeps only maps where always running to the nearest brazier fails.

Indoor rooms wear the look of the biome they lie in and keep their own rules (`LOOK` in game/wild.gd): the Quarry for r4, r9, r10
and r12, the forest for r5, r8 and r14, frost for r6, r13 and r20. The keep (r0 to r3, r7, r11) stays stone, and the Waterworks keeps its own.

## Items and recipes

`items.json` is the one list of items and recipes: names, tooltip text, backpack shapes and what combines into what. The
game reads it through `game/items.gd` (`Items.combine(a, b)` gives the recipe for a pair), and `tools/route_harness.py`
reads it too. Every recipe is two different parts and one tool, chosen so that a player can guess it from the pictures.
What each chest holds is `CHEST_ITEMS` in `tools/build_rooms.py`; a chest can hold more than one part.

Scarcity: the zone before the bag door has four Wooden Handles in reach of everyone (r0, r3, r8, r7) and three handle tools
that are not bag-board tools, so there is always one left for a hammer. The route harness checks every set of choices, and
every state an old save can be in.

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
6. **Tether + Ladder:** impossible in the main route, both need the one rope (the Pit Pull rope can make it possible).
7. **Hand Saw + Cutter:** impossible in the main route, both need the one rope (the Pit Pull rope can make it possible).
8. **Hammer + Cutter:** impossible in the main route, both need the one head (the Metal Cache head can make it possible).

Checked on paper: no set of choices leaves the ending unreachable. The worst case is choice 5, where the
boulder route is lost but the vine route stays. The route through the second door (r7 shortcut at (11,9))
is optional and needs a shaft and a rope touching in the bag. The ending never depends on it.

## Plan: chests and tools matter more

Decided with nemikan: chests and tools should matter more. The plan, built in pieces, lodestone first.

1. Lodestone: in an early chest (r1, before the Workshop), so the Magnet Glove and the Repulsor Badge are
   available for most of the run. The second Gatehouse door gives a different reward. Built in the first piece;
   for now it is a Pyre Crystal, and it moves to a new element in the rewards piece.
2. Rewards: keep one or two Pyre Crystals and replace the rest with things that do something new. Candidates from
   the design doc: Resin (Oil Dispenser makes crates slide; Glue Pot joins two crates) and a second element
   (Gale Rune pushes light things from a distance; Hydro Catalyst). Choose the two that make the best puzzles with
   ice, pits, logs and lasers.
3. Each new tool gets a safe first use, at least two real uses in rooms, an icon, a tooltip and a place in the
   assets file.
4. Metal crates in at least two main-route rooms, so the Magnet Glove and the Repulsor Badge each open a shortcut or
   a second way through that the other cannot. Not yet built.
5. Scarcity holds: no run can have everything, and every set of choices reaches the ending. The route harness and
   the selftest are extended with each piece.

East Thicket shortcut (built): a metal crate plugs the corridor to the east door at (14,5). The Magnet Glove, used from
(14,3) facing south, parks it at (14,4): 9 moves from the middle of the room to the east door, down from 17. The room can
be finished without it.
Resin and the Oil Dispenser (built, first use only): the South Creek chest (r6) holds Resin, in place of a Pyre
Crystal. At the workbench, Resin makes the Oil Dispenser (key 8). Using it on bare floor in front of the player turns
that cell to ice until the room is reset: crates slide across it and stop at the first cell that isn't oiled. Two
charges per room. The main-route use is still to do: a place where oiled floor is the way past something.

Oil Arch (built, r11): a fourth way into the Gatehouse. It opens from a second doorway on the Workshop's north side (2,0),
and its east door leads into the Gatehouse's west side at (0,2). The player never stands on the arch, so one shove has to
carry the crate the whole way to its plate, over two oiled cells. Oil goes on the cell the player faces, so the player
has to walk toward that cell from behind. The solver follows that rule.

North Pass badge (built): the Repulsor Badge is a third way past the r4 boulder. The metal crate at (11,2) is pushed west
into the column from (12,2), then north from (10,3), stepping in behind it. At the boulder both are smashed and the north
exit opens. This works before or after the wooden crates are solved.

Built so far: step 1 (the lodestone chest, the Pyre reward at the second door). The route harness reports no dead
ends with the new placement.

## Plan: Glue Pot rooms and the Gale Rune (next thread)

Built so far on claude/glue-pot: the glue rules in the solver and the game (fused crates, the deep gap 'D', glue charges,
undo and reset), the solver proof of a deep-gap room (unsolvable without glue, solvable in nine moves with one charge),
and the room state a save keeps (INTERFACES.md). Not built: the glue rooms on the map, the harness, the ninth-slot
screenshot, and the merge into the main checkout.

Glue use one (next): an entrance on the Workshop side (reachable without oil), a deep gap between two chambers, and an
exit toward the Gatehouse or beyond. The proof: unsolvable without glue, solvable with one charge. Route check: the
ending must still be reachable by every other way in.

Glue use two (after): a short bridge on a side route to a chest, so glue shortens a route instead of only blocking one.

Safe first use: a deep gap in a room where a reset restores everything, so a mistake costs nothing.

Gale Rune (after glue is merged): the second element. It pushes a light crate or a log from a distance, one step, in the
direction the player faces, along an open line. It stays distinct from the Repulsor Badge, which moves heavy metal up
close. Safe first use: a log on a pit. Two real uses: a log across a gap, and a crate onto a plate past a wall.

## Status

Done: the rolling log (player and crate push it), the Log Gap (r8), the Metal Cache (r9, Repulsor Badge), the
Pit Pull (r10, Magnet Glove), each side chest with its own puzzle, the metal crate rule and look, the colour
lock with shapes, the crafting-state route check (`tools/route_harness.py`), backpack drag and item art, shorter
hints, and the smooth walk.

Still to do: a scripted replay of the lodestone crafting orders in the real game, and the Metal Cache and Pit Pull
depth pass (the Log Gap got one; the other two are still simpler puzzles).

Route check: `tools/route_harness.py` explores every order of collecting, crafting and augmenting, and checks that
every reachable state can still reach the ending (no drop action, since a dropped part is picked up again).

## Side areas (optional, not needed for the ending)

Hand-made rooms live in `side_rooms.json` and are linked in `LINKS` in zone.gd. The main route above never
enters them. Each side area has its own chest puzzle, and each reward is a part no other chest gives.

| Room | Name | Entered from | What it needs | Chest puzzle | Reward |
|---|---|---|---|---|---|
| r8 | Log Gap | r5 south edge | The log drops into a two-cell pit gap, then two crates go onto the plates. | toggle chain | Pyre Crystal |
| r9 | Metal Cache | r4 west edge | The Repulsor Badge, twice over: for the plates that open the inner gate, and for the way past it. | sequence (2, 0, 3, 1) | Hardened Steel Head |
| r10 | Pit Pull | r0 west edge | Three crates on plates open the gate. Then the Magnet Glove clears the way to the chest. | count match | Coiled Rope |

So a run with the Repulsor Badge gets the Metal Cache head, and a run with the Magnet Glove gets the Pit Pull rope. The
lodestone is one part, so a run gets one of the two. The Hammer and the Cutter both need a head, so a run that opens
the Metal Cache can have both. The side areas are not checked against the main route yet; that is the route check.

Route check: `prototype/tools/route_harness.py` explores every order of collecting, crafting and augmenting, and
checks that every reachable state can still reach the ending (no drop action, since a dropped part is picked up
again). It currently reports no dead ends.

Metal crates cannot be pushed by hand, by the player or a crate. Only the Magnet Glove and the Repulsor Badge move them (zone.gd `_move`, crate_solver.py treats 'm' as a solid cell).

## Zone 2: the Waterworks (r15 to r21)

The Gatehouse's bag door leads into it, and stays open once passed. Built and proven by `tools/build_rooms.py` into
`zone2_rooms.json`; the art is made by `tools/zone2_art.py`.

The idea: a sluice wheel swaps the flooded and the dry channels of its room. A dry channel is floor. In a flooded one a
crate floats, and the player can stand on it. Pools never drain. The rules are in INTERFACES.md.

| Room | Name | What it asks | Actions | Chest |
|---|---|---|---|---|
| r15 | Spillway | Teaches the wheel. The chest is behind an airlock whose spindle needs the Valve Handle | 11 | Coiled Rope |
| r16 | Stepping Stones | Teaches floating crates: cross on one, drain the channel, fetch it back. The chest has one way in for the Magnet Glove and one for the Repulsor Badge | 33 | Wooden Shaft |
| r17 | Valve Hall | Both channels and one wheel on the near side. Workbench. Three blocked ways on | 27 | Valve Handle |
| r18 | Reservoir | North, past the boulder. A pool that needs a crate for good | 21 | Resin |
| r19 | Overgrown Cistern | East, past the vines. Three channels, two wheels | 24 | Lodestone |
| r20 | Frozen Sluice | South, past the log. Crates slide over ice into the water | 18 | Hardened Steel Head |
| r21 | Deep Sluice | The three ways meet. Its spindle needs the Valve Handle. The exit is behind the plates | 29 | none |

Every player who passes the bag door has a Heavy Hammer, a Hand Saw or a Precision Cutter, so at least one way out of the
Valve Hall is always open (checked by `tools/route_harness.py`). The spare parts in the chests allow the tools that zone 1's
scarcity ruled out, which opens the other ways and zone 1's side rooms.

Next for this zone: uses for the oil, the glue and the Gale Rune (each room already gives one charge of glue and of gale),
and more rooms after the Deep Sluice. A save made at today's ending will step through once that exit leads on, as saves
from the old ending at the bag door do now (`_step_past_old_ending` in save_game.gd).
