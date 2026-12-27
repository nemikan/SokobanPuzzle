extends RefCounted
## Tool rules. Pure logic. Each tool is crafted, never found.
## A tool works on a tile when TILE_FOR or EXTRA_TILES says so. An axe set alight in an old save also works on vines.
## Lodestone tools act on crates (lodestone_move). Coiled Rope tools clear a gap blocker as a second way past it.
## New tools and new tile effects go here, so the scene script only asks "does this tool work here?".

const ORDER := ["hammer", "saw", "cutter"]
const TILE_FOR := {"o": "hammer", "l": "saw", "v": "cutter"}

# Second ways past a blocker. Each entry is a tool and the blocker tiles it also clears.
# Torch: burns a vine. Grapple: hooks a log or a vine and pulls it clear of the gap.
# Rope Ladder: climbs over a boulder or a log.
const EXTRA_TILES := {"tether": ["l", "v"], "ladder": ["o", "l"], "torch": ["v"]}

const LODESTONE_TOOLS := ["magnet", "repulsor"]


static func works(tool: String, tile: String, saw_augmented: bool) -> bool:
	if TILE_FOR.get(tile, "") == tool:
		return true
	if EXTRA_TILES.get(tool, []).has(tile):
		return true
	return tool == "saw" and saw_augmented and tile == "v"


# Lodestone: crates only. The Magnet Glove pulls the crate two cells ahead one cell toward you.
# The Repel Shield pushes the crate one cell ahead one cell away from you.
# crates: Dictionary of Vector2i -> true. free: Callable(Vector2i) -> bool, true where a crate may land.
# Returns {"from": Vector2i, "to": Vector2i}, or {} when nothing moves.
static func lodestone_move(tool: String, pos: Vector2i, dir: Vector2i, crates: Dictionary, free: Callable) -> Dictionary:
	var src := Vector2i.ZERO
	var dst := Vector2i.ZERO
	if tool == "magnet":
		src = pos + dir * 2
		dst = pos + dir
	elif tool == "repulsor":
		src = pos + dir
		dst = pos + dir * 2
	else:
		return {}
	# only metal crates answer a lodestone: crates map to true (wood) or "metal"
	if not (crates.get(src, null) is String) or crates.get(src) != "metal":
		return {}
	if crates.has(dst) or not free.call(dst):
		return {}
	return {"from": src, "to": dst}
