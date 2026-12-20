extends RefCounted
# Loads and caches the JSON files in res://data. Errors are reported, never swallowed.
# Cached dictionaries are shared: callers must not modify them (use duplicate(true)).

static var _cache := {}

static func load_json(path: String) -> Dictionary:
	if _cache.has(path):
		return _cache[path]
	var out := {"ok": false, "data": {}, "error": ""}
	if not FileAccess.file_exists(path):
		out["error"] = "missing data file " + path
		return out
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		out["error"] = "invalid JSON in " + path
		return out
	out["ok"] = true
	out["data"] = parsed
	_cache[path] = out
	return out

static func economy() -> Dictionary:
	return load_json("res://data/economy.json")

static func yard() -> Dictionary:
	return load_json("res://data/yard.json")

static func trucks() -> Dictionary:
	return load_json("res://data/trucks.json")
