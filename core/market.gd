extends RefCounted
# The order board of a depot: which loads are offered there on a given day. Offers are worked out from the depot, the day
# and the number of jobs done, never stored, so the same day always shows the same board and reloading cannot reroll it.
# What an order pays follows from the distance by the legal road route, the weight, the kind of goods, the season and how
# urgent it is. Loads for a home run come from the same rule: every depot both sends and receives goods.
# All names, rates and rules are fictional game values from data/road_job_30km.json. Caller: core/road_run.gd.

const Money = preload("res://core/money.gd")
const Axle = preload("res://core/axle.gd")
const Spec = preload("res://core/vehicle_spec.gd")

var cfg := {}
var depots := {}
var scale := 1.0
var map = null
var _km := {}                        # "A>C" -> driven km by the legal route
var _specs := {}

func setup(market_cfg: Dictionary, depots_in: Dictionary, map_in, scale_in: float) -> void:
	cfg = market_cfg
	depots = depots_in
	map = map_in
	scale = scale_in
	_km.clear()

func spec_of(truck_id: String) -> Spec:
	if not _specs.has(truck_id):
		_specs[truck_id] = Spec.load_default(truck_id)
	return _specs[truck_id]

# Driven kilometres between two depots by the legal route, or -1.
func km(a: String, b: String) -> float:
	var key := a + ">" + b
	if not _km.has(key):
		var r: Dictionary = map.route(String(depots[a]["approach_node"]), String(depots[b]["approach_node"]))
		_km[key] = float(r["length"]) / 1000.0 if r["ok"] else -1.0
	return _km[key]

func in_season(cargo_id: String, month: int) -> bool:
	return not cfg["cargo"][cargo_id].has("season") or float(month) in cfg["cargo"][cargo_id]["season"]

# The freight for a load: base + distance + tonne-kilometres, more in season and when urgent. Integer paise, whole rupees.
func freight_paise(cargo_id: String, kg: int, km_driven: float, urgent: bool, month: int) -> int:
	var c: Dictionary = cfg["cargo"][cargo_id]
	var km_r := roundi(km_driven * scale)
	var p := int(cfg["base_paise"]) + km_r * int(cfg["km_paise"]) + Money.round_div(kg * km_r * int(c["rate_paise_tkm"]), 1000)
	if c.has("season"):
		p = Money.round_div(p * (112 if in_season(cargo_id, month) else 90), 100)
	if urgent:
		p = Money.round_div(p * int(cfg["urgent_percent"]), 100)
	return Money.round_div(p, 1000) * 1000

# The orders on the board: up to cfg.offers loads, then one empty run to where trucks are wanted.
func board(home: String, day: int, job_seq: int, month: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s|%d|%d|%d" % [home, day, job_seq, int(cfg["seed"])])
	var pool: Array = []
	for id: String in cfg["cargo"]:
		if home in cfg["cargo"][id]["from"]:
			pool.append(id)
			if cfg["cargo"][id].has("season") and in_season(id, month):
				pool.append(id)                                                # goods in season come up twice as often
	var out: Array = []
	var used := {}
	var guard := 0
	var has_light := false
	while out.size() < int(cfg["offers"]) and guard < 60 and not pool.is_empty():
		guard += 1
		var id: String = pool[rng.randi() % pool.size()]
		var c: Dictionary = cfg["cargo"][id]
		var tos: Array = []
		for t: String in c["to"]:
			if t != home and km(home, t) > 0.0:
				tos.append(t)
		var sizes: Array = c["sizes"]
		var size := String(sizes[rng.randi() % sizes.size()])
		var roll_to := rng.randi()
		var roll_kg := rng.randf()
		var urgent := rng.randf() < 0.25
		if tos.is_empty() or used.has(id):
			continue
		if not has_light and "light" in sizes:
			has_light = true
			size = "light"                                                     # there is always work for the smallest truck, if the goods allow it
		used[id] = true
		var to := String(tos[roll_to % tos.size()])
		var span: Array = cfg["size_kg"][size]
		out.append(offer("%s%d-%d" % [home, day, out.size() + 1], id, home, to, roundi(lerpf(float(span[0]), float(span[1]), roll_kg) / 100.0) * 100, size, urgent, month))
	var others: Array = []
	for t: String in depots:
		if t != home and km(home, t) > 0.0:
			others.append(t)
	if not others.is_empty():
		out.append({"id": "%s%d-empty" % [home, day], "job": "", "from": home, "to": String(others[rng.randi() % others.size()])})
	return out

func offer(id: String, cargo_id: String, from: String, to: String, kg: int, size: String, urgent: bool, month: int) -> Dictionary:
	var c: Dictionary = cfg["cargo"][cargo_id]
	var d := km(from, to)
	var pay := freight_paise(cargo_id, kg, d, urgent, month)
	var fee := Money.round_div(pay * int(cfg["driver_percent"]) + int(cfg["driver_base_paise"]) * 100, 100000) * 1000
	var tight := urgent or bool(c.get("perishable", false))
	var due := int(c["load"]) + int(cfg["slack_minutes"]) + roundi(d * scale / float(cfg["plan_kmh"]) * 60.0 * (1.0 if tight else 1.5))
	return {"id": id, "job": "market", "from": from, "to": to, "cargo": cargo_id, "kg": kg, "size": size, "urgent": urgent, "km": roundi(d * scale),
		"def": {"name": "%s to %s" % [String(c["name"]), String(depots[to]["town"])], "cargo": cargo_id, "driver_fee_paise": fee, "owner_revenue_paise": pay,
			"load_minutes": int(c["load"]), "unload_minutes": int(c["load"]), "bay_rule": "depot", "due_minutes": due}}

# Why this truck cannot take this order, in words, or "" when it can. The body is checked first, then the axles.
func refusal(o: Dictionary, spec: Spec) -> String:
	if String(o.get("job", "")) == "":
		return ""
	var bodies: Array = cfg["cargo"][String(o["cargo"])]["bodies"]
	if not spec.body in bodies:
		var names: Array = []
		for b: String in bodies:
			names.append(String(Spec.BODY_TEXT[b]))
		return "%s needs a truck with %s, this one has %s" % [String(cfg["cargo"][String(o["cargo"])]["name"]), " or ".join(PackedStringArray(names.map(_article))), _article(Spec.BODY_TEXT[spec.body])]
	if int(o["kg"]) > spec.payload_kg():
		return "Too heavy: %s kg, this truck carries %s kg" % [Money.group_indian(int(o["kg"])), Money.group_indian(spec.payload_kg())]
	var rep := Axle.check(spec, int(o["kg"]), spec.cargo_pos_mm)
	return "" if rep["ok_load"] else String(rep["problems"][0])

static func _article(s: String) -> String:
	return ("an " if s[0] in "aeio" else "a ") + s

# The smallest company truck that may carry this order, for the employed driver.
func company_truck(o: Dictionary) -> String:
	var best := ""
	var least := 1 << 30
	for id: String in cfg["company_trucks"]:
		var s := spec_of(id)
		if refusal(o, s) == "" and s.payload_kg() < least:
			best = id
			least = s.payload_kg()
	return best

func order_text(o: Dictionary, mode: String) -> String:
	if String(o.get("job", "")) == "":
		return "Drive empty to %s" % String(depots[String(o["to"])]["name"])
	var d: Dictionary = o["def"]
	return "%s%s    /    %s kg    /    %d km    /    %s    /    due in %d h %02d min" % ["URGENT  " if bool(o["urgent"]) else "", String(d["name"]), Money.group_indian(int(o["kg"])), int(o["km"]),
		Money.to_text(int(d["driver_fee_paise"] if mode == "employee" else d["owner_revenue_paise"])), int(d["due_minutes"]) / 60, int(d["due_minutes"]) % 60]

# A saved order must be one this market could have written: known goods and places, and the freight its own rule gives.
func valid(o: Variant) -> bool:
	if typeof(o) != TYPE_DICTIONARY or not depots.has(o.get("from")) or not depots.has(o.get("to")) or o["from"] == o["to"] or typeof(o.get("id")) != TYPE_STRING:
		return false
	if o.get("job") == "":
		return true
	if o.get("job") != "market" or not cfg["cargo"].has(o.get("cargo")) or not Money.is_whole(o.get("kg")) or typeof(o.get("urgent")) != TYPE_BOOL or typeof(o.get("def")) != TYPE_DICTIONARY:
		return false
	for month in range(1, 13):                                                 # the month it was written in is not kept
		var again := offer(String(o["id"]), String(o["cargo"]), String(o["from"]), String(o["to"]), int(o["kg"]), String(o.get("size", "")), bool(o["urgent"]), month)
		if again["def"]["owner_revenue_paise"] == int(o["def"].get("owner_revenue_paise", -1)) and again["def"]["driver_fee_paise"] == int(o["def"].get("driver_fee_paise", -1)):
			return true
	return false
