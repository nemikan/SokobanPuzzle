# Art

Every picture the game draws is a PNG in this folder. `assets.json` says which file goes with which name.

## Swapping an image

1. Make a PNG. 16x16 is what the game is drawn for, but any size works: it is scaled to the tile.
2. Put it in `tiles/` (for floors, walls, crates, plates and the like) or `items/` (for backpack and bag icons).
3. Either replace the file with the same name, or change one line in `assets.json`, for example:
   `"hammer": "items/my_hammer.png"` under `"items"`.
4. Restart the game with F5. There is no code change.

If a file is missing, the game draws a black and magenta check in its place, so you can see what needs an image.

## What the generator does

`tools/gen_art.py` writes one PNG per tile and item, and `assets.json`. It skips any file you have replaced by hand
(it records the hash of each generated file in `generated.json`), so a rerun will not undo your swap.
Tiles that came from Kenney's Tiny Dungeon (walls and the chest) are written by `tools/pack_import.py`, which
recolours them to our palette. See `CREDITS.md`.
Zone 2's images (`w2_*`, water, wheels, the Valve Handle) are written by `tools/zone2_art.py`, which always overwrites them.

## Files

- `assets.json`: name -> file, for tiles, items, and the player sheet.
- `tiles/`, `items/`: the images the game reads.
- `player.png`: the hero sprite sheet (5 columns by 4 rows of 16px frames).
- `pack_source/`: the untouched Tiny Dungeon tiles we took, for checking the import.
- `CREDITS.md`: sources and licences.
