extends RefCounted
# Reads the tooltip and inspect text from game/descriptions.json. Kept in one file so it is easy to edit.

const PATH := "res://prototype/game/descriptions.json"
static var _data: Dictionary = {}


# section: "tiles", "boxes", "items" or "controls". Returns {} when there is no entry.
static func entry(section: String, id: String) -> Dictionary:
	if _data.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if typeof(parsed) != TYPE_DICTIONARY:
			push_error("descriptions.json could not be read")
			_data = {"_bad": true}
			return {}
		_data = parsed
	var sec: Dictionary = _data.get(section, {})
	return sec.get(id, {})
