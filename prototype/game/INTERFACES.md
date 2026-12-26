# Prototype interfaces

Shared contracts for the prototype. Keep changes here small and agree them before code depends on them.

## Layout data (prototype/rooms.json)
Written by `prototype/tools/build_rooms.py`. Each room is keyed `r0`..`r7`:
- `name`, `hint`, `spawn` ([x, y], always open floor), `rows` (9 strings of 16 characters)
- `solution`: move string that clears the room's crate puzzle, or null
- `chest`: `{ "type", "item", "start", "solution" }`
  - `type` is one of `lights`, `sequence`, `rotate` (see puzzle_panels.gd)
  - `item` is an item id (below)
  - `start` and `solution`: panel data; `solution` is a list of press indices

Tile characters: `#` wall, `.` floor, `p` plate, `b` crate, `g` gate, `k` bag door, `o` boulder,
`v` vine, `l` log, `W` workbench, `B` bag board, `x` exit, `C` chest, `@` spawn marker (not used).

## Items (item ids)
`shaft`, `head`, `rope`, `pyre`, `lodestone`, `hammer`, `saw`, `cutter`, `tether`, `ladder`, `magnet`, `repulsor`.
Tools are crafted, never found. Parts: shaft (2 per run), head (1), rope (1), pyre (plenty), lodestone (1, no chest yet).
Coiled Rope pair: `tether` (Tether Hook) or `ladder` (Rope Ladder), each from one rope.
Lodestone pair: `magnet` (Magnet Glove) or `repulsor` (Repulsor Badge), each from one lodestone.
Use keys 1-7 in the world (`USE_TOOLS` in zone.gd). Names in `zone.gd` (`ITEM_NAMES`).
Names and descriptions live in `zone.gd` (`ITEM_NAMES`, `ITEM_DESC`) until the item module exists.

## Chest puzzles (prototype/game/puzzle_panels.gd)
Each kind implements:
- `state(kind, start, history) -> Variant`
- `solved(kind, start, history) -> bool`
- `press_count_limit(kind, start) -> int`
A press is an int index. Undo drops the last press. Reset empties the history. Adding a kind means
adding a match arm to each function and a `type` in build_rooms.py that stores `start` and `solution`.

## Backpack (planned: prototype/game/backpack.gd)
Grid 6x4. Each item has a shape (list of Vector2i cells) and an origin and rotation.
Rules still to settle: drops must stay retrievable; no item may block the only path to a required item.

## Crate mechanics and tools (planned)
Each mechanic is a script that can alter the tile grid on push, step or tool use, and reports whether
it is solvable to the solver. Not yet written.

## Route test (prototype/selftest.gd)
Replays solutions for every craft set and checks the expected outcome. Any new mechanic adds steps here.
