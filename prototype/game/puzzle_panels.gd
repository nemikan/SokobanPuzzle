extends RefCounted
## Registry for chest puzzles. Each panel kind is its own script in prototype/game/panels/ behind the
## same interface (state, solved, press_limit). Adding a kind: add a script there, add a line to KINDS,
## and have build_rooms.py store its start and solution.

const KINDS := {
	"lights": preload("res://prototype/game/panels/lights_panel.gd"),
	"sequence": preload("res://prototype/game/panels/sequence_panel.gd"),
	"rotate": preload("res://prototype/game/panels/pipe_panel.gd"),
	"toggle_chain": preload("res://prototype/game/panels/toggle_chain_panel.gd"),
	"count_match": preload("res://prototype/game/panels/count_match_panel.gd"),
}


static func state(kind: String, start: Variant, history: Array) -> Variant:
	return KINDS[kind].state(start, history)


static func solved(kind: String, start: Variant, history: Array) -> bool:
	return KINDS[kind].solved(start, history)


static func press_limit(kind: String, start: Variant) -> int:
	return KINDS[kind].press_limit(start)


static func toggle_lights(cells: Array, i: int) -> void:
	KINDS["lights"].toggle(cells, i)
