extends RefCounted
# Versioned, recoverable save files.
#   line 1: header JSON {"format","version","save_seq","sha256","saved_unix"}
#   line 2: payload JSON, covered by the SHA-256 in the header
# A save is written to <path>.tmp, read back and verified, the current file is kept as <path>.bak,
# then the temp file is renamed into place. After a crash at any step, read() returns the newest
# file that still verifies. Version 1 files from the starter (a bare JSON object with "v":1) still load.

const FORMAT := "ibt-save"
const VERSION := 2

# JSON.parse_string prints an engine error for damaged text; a damaged save is an expected case here.
static func _json(text: String) -> Variant:
	var j := JSON.new()
	if j.parse(text) != OK:
		return null
	return j.data

static func build_text(payload: Dictionary, save_seq: int) -> String:
	var body := JSON.stringify(payload)
	var header := {"format": FORMAT, "version": VERSION, "save_seq": save_seq,
		"sha256": body.sha256_text(), "saved_unix": int(Time.get_unix_time_from_system())}
	return JSON.stringify(header) + "\n" + body

# Returns {"ok", "payload", "version", "save_seq", "legacy", "error"}.
static func parse_text(text: String) -> Dictionary:
	var out := {"ok": false, "payload": {}, "version": 0, "save_seq": 0, "legacy": false, "error": ""}
	var nl := text.find("\n")
	if nl < 0:
		var bare: Variant = _json(text)
		if typeof(bare) == TYPE_DICTIONARY and bare.get("v") == 1 and not bare.has("format"):
			out["ok"] = true
			out["payload"] = bare
			out["version"] = 1
			out["legacy"] = true
			return out
		out["error"] = "not a save file"
		return out
	var header: Variant = _json(text.substr(0, nl))
	var body := text.substr(nl + 1)
	if typeof(header) != TYPE_DICTIONARY or header.get("format") != FORMAT:
		out["error"] = "unknown save format"
		return out
	var version: Variant = header.get("version")
	if typeof(version) not in [TYPE_INT, TYPE_FLOAT] or int(version) < 2:
		out["error"] = "bad save version"
		return out
	if int(version) > VERSION:
		out["error"] = "this save was made by a newer game version (%d)" % int(version)
		return out
	if header.get("sha256") != body.sha256_text():
		out["error"] = "checksum mismatch (file is damaged or edited)"
		return out
	var payload: Variant = _json(body)
	if typeof(payload) != TYPE_DICTIONARY:
		out["error"] = "payload is not an object"
		return out
	out["ok"] = true
	out["payload"] = payload
	out["version"] = int(version)
	out["save_seq"] = int(header.get("save_seq", 0))
	return out

static func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "missing", "payload": {}, "save_seq": -1, "legacy": false, "version": 0}
	return parse_text(FileAccess.get_file_as_string(path))

# Reads the newest valid file among <path>, <path>.tmp and <path>.bak.
# Returns {"ok", "payload", "source", "save_seq", "legacy", "recovered", "error"}.
static func read(path: String) -> Dictionary:
	var best := {"ok": false, "payload": {}, "source": "", "save_seq": -1, "legacy": false, "recovered": false, "error": "no save found"}
	var problems: Array[String] = []
	for suffix in ["", ".tmp", ".bak"]:
		var r := _read_file(path + suffix)
		if r["ok"] and int(r["save_seq"]) > int(best["save_seq"]):
			best = {"ok": true, "payload": r["payload"], "source": suffix if suffix != "" else "main",
				"save_seq": int(r["save_seq"]), "legacy": r["legacy"], "recovered": suffix != "", "error": ""}
		elif not r["ok"] and r["error"] != "missing":
			problems.append("%s: %s" % [path + suffix, r["error"]])
	if not best["ok"] and not problems.is_empty():
		best["error"] = "; ".join(problems)
	return best

# Writes atomically and keeps the previous good file as .bak. `crash_at` is for tests only:
# "tmp" stops after the temp file is verified, "backup" stops after the old file is moved to .bak.
static func write(path: String, payload: Dictionary, crash_at: String = "") -> Dictionary:
	var current := read(path)
	var seq: int = int(current["save_seq"]) + 1 if current["ok"] else 1
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "cannot open " + tmp}
	f.store_string(build_text(payload, seq))
	f.flush()
	var write_err := f.get_error()
	f.close()
	if write_err != OK:
		return {"ok": false, "error": "write failed"}
	var check := _read_file(tmp)
	if not check["ok"] or int(check["save_seq"]) != seq:
		return {"ok": false, "error": "verification failed: " + String(check["error"])}
	if crash_at == "tmp":
		return {"ok": false, "error": "simulated crash"}
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + ".bak"):
			DirAccess.remove_absolute(path + ".bak")
		if DirAccess.rename_absolute(path, path + ".bak") != OK:
			return {"ok": false, "error": "cannot keep the previous save"}
	if crash_at == "backup":
		return {"ok": false, "error": "simulated crash"}
	if DirAccess.rename_absolute(tmp, path) != OK:
		return {"ok": false, "error": "cannot move the new save into place"}
	return {"ok": true, "error": "", "save_seq": seq}

static func delete_all(path: String) -> void:
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
