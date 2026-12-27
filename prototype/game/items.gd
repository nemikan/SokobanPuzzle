extends RefCounted
## The items and recipes, read once from prototype/items.json. That file is the only place they are written down.
## Everything here is plain data, so the backpack, the workbench and the tests all read the same list.

const PATH := "res://prototype/items.json"

static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _data


# item id -> one field of every item ("name", "kind", "line", "nudge")
static func field(key: String) -> Dictionary:
	var out := {}
	for id in data()["items"]:
		out[id] = data()["items"][id].get(key, "")
	return out


static func colours() -> Dictionary:
	var out := {}
	for id in data()["items"]:
		out[id] = Color(data()["items"][id]["colour"])
	return out


# item id -> the cells it covers in the backpack
static func shapes() -> Dictionary:
	var out := {}
	for id in data()["items"]:
		var cells := []
		for c in data()["items"][id]["shape"]:
			cells.append(Vector2i(int(c[0]), int(c[1])))
		out[id] = cells
	return out


# Each recipe: {"out", "ins": [two item ids], "desc", "line"}, and "via" (an item that must be held but is not used up)
# when items.json gives one.
static func recipes() -> Array:
	var names := field("name")
	var out := []
	for r in data()["recipes"]:
		var rec: Dictionary = r.duplicate(true)
		rec["line"] = "%s = %s + %s" % [names[r["out"]], names[r["ins"][0]], names[r["ins"][1]]]
		out.append(rec)
	return out


# The recipe two items make together, whichever is named first, or {} when they make nothing.
static func combine(a: String, b: String) -> Dictionary:
	for r in recipes():
		if a != b and r["ins"].has(a) and r["ins"].has(b):
			return r
	return {}


static func use_order() -> Array:
	return data()["use_order"]


# The key that uses the tool at a place in the tool bar.
static func use_key(i: int) -> String:
	return (data()["keys"] as String).substr(i, 1)
