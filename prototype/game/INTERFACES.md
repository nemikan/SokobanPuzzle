# Prototype interfaces

Shared contracts for the prototype. Keep changes here small and agree them before code depends on them.

## Layout data (prototype/rooms.json)
Written by `prototype/tools/build_rooms.py` from `prototype/tools/room_layouts.py` (edit the layouts there, not here). It
needs Node.js, because the solver (`tools/room_solver.mjs`) is a Node script. `tools/room_gen.mjs` searches for new layouts. Each room is keyed `r0`..`r14`:
- `name`, `hint`, `spawn` ([x, y], always open floor), `rows` (up to 12 strings of up to 21 characters)
- `solution`: the keys that solve the crate puzzle from the spawn. N S W E are moves; a digit is that tool's key
  (6 Magnet Glove, 7 Repulsor Badge, 8 Oil Dispenser, 9 Glue Pot, 0 Gale Rune), used the way the player then faces
- `chest`: `{ "type", "item", "start", "solution" }`
  - `type` is one of `lights`, `sequence`, `rotate` (see puzzle_panels.gd)
  - `item` is an item id (below)
  - `start` and `solution`: panel data; `solution` is a list of press indices

Tile characters: `#` wall, `.` floor, `p` plate, `b` crate, `g` gate, `k` bag door, `o` boulder,
`v` vine, `l` log, `W` workbench, `B` bag board, `x` exit, `C` chest, `@` spawn marker (not used).

## Items and recipes (prototype/items.json)
The only place items and recipes are written down. `game/items.gd` reads it:
- `Items.recipes()`: each `{out, ins: [a, b], desc, line}`; always two different parts. `Items.combine(a, b)`: the recipe for a
  pair in either order, or `{}`.
- `Items.field("name" | "kind" | "line" | "nudge")`, `Items.shapes()`, `Items.colours()`, `Items.use_order()`, `Items.use_key(i)`.
- zone.gd keeps `ITEM_NAMES`, `RECIPES`, `BP_SHAPE`, `USE_TOOLS` and so on as views of that data.
Ids kept from the first version so that saves still load: `saw` is the Axe, `cutter` the Sickle, `tether` the Grapple, `gale` the
Feather Fan, `pyre` the Ember Crystal and `handle` the Valve Wheel.
A room's chest is `{item, also: [...]}`; `zone.gd _chest_items(id)` gives everything in it.

## Chest puzzles (prototype/game/puzzle_panels.gd)
Each kind implements:
- `state(kind, start, history) -> Variant`
- `solved(kind, start, history) -> bool`
- `press_count_limit(kind, start) -> int`
`rotate` (pipes) stores its `start` as `{w, h, tiles, in, out, fixed, links}`; see `panels/pipe_panel.gd`. Its
boards are picked and checked in `tools/pipe_boards.py`.

A press is an int index (a pipe turned the other way is the index plus 100). Undo drops the last press. Reset empties the history. Adding a kind means
adding a match arm to each function and a `type` in build_rooms.py that stores `start` and `solution`.

## Backpack (planned: prototype/game/backpack.gd)
Grid 6x4. Each item has a shape (list of Vector2i cells) and an origin and rotation.
Rules still to settle: drops must stay retrievable; no item may block the only path to a required item.

## Crate mechanics and tools (planned)
Each mechanic is a script that can alter the tile grid on push, step or tool use, and reports whether
it is solvable to the solver. Not yet written.

## Route test (prototype/selftest.gd)
Replays solutions for every craft set and checks the expected outcome. Any new mechanic adds steps here.

## Two-cell log piece (solver and game)
Rows mark both cells of a piece with `T`. The room's `pieces` list gives each piece as `[x, y, o]`: the anchor
cell (x, y), and `o` is `H` (cells x and x+1) or `V` (cells y and y+1). Each `T` cell must belong to a piece.
Rules, in tools/crate_solver.py (`push_piece`):
- The player cannot enter a piece cell. A crate can be pushed into one; the crate then takes that cell.
- Pushed across its length (perpendicular): both cells move one step. Event `roll`.
- Pushed on its end (along its length): the piece moves one step along itself. Event `roll`.
- The moved cells must be floor: not solid, not a log, not a crate, not another piece, and not a plate, ice or
  switch. A moved cell that is a pit blocks the move, unless every moved cell is a pit.
- If both moved cells are pits, the piece falls in: both pits become floor and the piece is gone. Event `fall`.
- Pieces ignore lasers (a laser only stops crates).
Game side (zone.gd `_push_piece`): the piece is the `T` tile on each cell plus an entry in the room's `pieces` list.
The Log Gap is room r8 in `prototype/side_rooms.json` (linked from r5's south edge). Side areas live in that file, not rooms.json, so build_rooms.py does not overwrite them. The player can push a piece too (`_push_piece` in zone.gd, `push_piece` in the solver).
Tests: `prototype/tools/test_log_piece.py` (solver) and `log_checks()` in `prototype/selftest.gd` (game, also covers r9).

## Save and load (prototype/game/save_game.gd)
One file owns saving. zone.gd and home_screen.gd call it.
- Persistent state is the list `FIELDS` in save_game.gd. A new persistent zone variable goes there.
- File: `user://saves/slot_N.json` (slot 0 is the game's save; slots 0 to 2 exist). The file holds `version`
  (currently 2), `saved_at`, `room` and `hero` (shown on the home screen) and `state`.
- The file also holds `layouts`, a fingerprint of each room. A room redesigned since the save starts fresh; items stay.
- Values are tagged so Vector2i and dictionary keys survive JSON: `{"__v2i": [x, y]}` and `{"__dict": [[k, v], ...]}`.
- Load checks the whole save before it changes anything. Missing, damaged, newer-version or wrong-shape saves are
  refused and the game is left as it was. Older versions are converted in `_upgrade()`, one version at a time.
- Calls: `write(z, slot)`, `load_slot(z, slot)`, `slot_info(slot)`, `delete_slot(slot)`; each returns "" on success
  or a message for the player. `autosave(z)` runs on room entry, chest opened and craft. F5 saves, F9 loads.
- Start: the zone opens the home screen (game/home_screen.gd): Continue, New game, Quit, then the hero choice.
  Replacing a save asks first. `prompt_on_start` turns the home screen off for tests and screenshot scripts.
- Tests: the selftest sets `SaveGame.dir` to `user://test_saves`, so the player's own save is never touched.

## Room state a save must keep (Glue Pot)
Everything that changes during play, kept in plain data per room (zone.gd `_fresh_room` builds it, `rooms[id]`
holds it, and undo copies it):
- `tiles`: the tile under each cell. Changes: a pit or deep gap filled to floor, a log or piece moved, oil made
  ice ("i"), a deep gap bridged to floor, and a gate or door opened by the room being solved.
- `boxes`: each crate cell. Values: `true` (wood), `"metal"`, or `"fused"` for each of the two cells of a fused crate.
- `fused`: one entry per fused crate, `{"a": Vector2i, "o": "H" or "V"}`: the first cell and the orientation. Its two
  cells are `a` and `a` plus one step (east for H, south for V).
- `pieces`: the two-cell log pieces, `{"a", "o"}`.
- `oil_left`: oil charges left in the room (starts at OIL_CHARGES).
- `glue_left`: glue charges left in the room (starts at the room's "glue" value, 0 by default).
A save should store the rooms' `tiles`, `boxes`, `fused`, `pieces`, `oil_left` and `glue_left`, plus each
room's collected chests and the player's inventory. A deep gap is "D" in the tiles; a lost crate is simply absent
from `boxes`. `Vector2i` values must be written as [x, y] and read back.

## Water (zone 2)
Tiles: `w` flooded channel, `u` dry channel, `~` pool, `V` sluice wheel, `U` bare spindle (turns with the `handle` item).
- Turning a wheel swaps every `w` and `u` in the room's `tiles`, so the letters always say how the water stands now, and
  undo, reset and saves need nothing extra. It does not turn while the player stands in a channel.
- `u` is floor for the player and for crates, but not plain floor: oil, dropped items and logs do not go on it.
- A crate pushed, gusted, pulled or shoved into water floats there. It cannot be pushed by hand, and the player can stand
  on it. A fused crate floats as a raft of two, and nobody pushes the raft they stand on.
- `zone.gd _can_stand` answers where the player can stand. `tools/room_solver.mjs` follows the same rules; its key for using
  the thing faced is `U`. In layouts `E`, `F` and `G` are a crate on `w`, `u` and `~` (solver only).
- Rooms carry `"zone": 2` in `zone2_rooms.json`; the zone picks the stone (`w2_` images) and the title shown on entry.

## Outdoor areas (prototype/wild_rooms.json, game/wild.gd)
Written by `tools/wild_layouts.py`. A room with `"biome"` may be up to 48 by 30 and is drawn by wild.gd. Extra tiles:
`%` keep wall, `t` tree, `e` stump, `q`/`Q` felled trunk (across, along), `r` brambles, `,` ash, `c` cliff, `H` hung ladder, `y` post,
`O` round boulder, `I` glare ice. The biome (`forest`, `quarry`, `frost`) picks the art in wild.gd's `SKIN`.
Room state gains `under` (what lies under each trunk) and `entry` (where a reset puts the player). Both are saved with the room.
`z.wild` and `z.wild_birds` are only for drawing and are never saved.

## Obstacle mini-games (prototype/obstacles.json, game/obstacle_panel.gd)
`z.play` is the open game or `{}`. `state`, `solved` and `move` are the rules; `solution` in each board is a list for `move`.
A new kind needs a branch in state/solved/press/draw, a generator in `tools/obstacle_boards.py` and an entry in `KIND`.
