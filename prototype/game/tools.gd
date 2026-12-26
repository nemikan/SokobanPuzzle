extends RefCounted
## Tool rules. Pure logic. Each tool is crafted, never found.
## A tool works on a tile when TILE_FOR says so. The fire-augmented Hand Saw also works on vines.
## New tools and new tile effects go here, so the scene script only asks "does this tool work here?".

const ORDER := ["hammer", "saw", "cutter"]
const TILE_FOR := {"o": "hammer", "l": "saw", "v": "cutter"}


static func works(tool: String, tile: String, saw_augmented: bool) -> bool:
	if TILE_FOR.get(tile, "") == tool:
		return true
	return tool == "saw" and saw_augmented and tile == "v"
