extends RefCounted
# The road job on the NH 48 pilot: two depots, an order board, four toll gates, a fuel bay, the dhaba meal, the
# business clock and the money, with a recoverable save. It is to the road scene what drive.gd is to the yard:
# the scene feeds it the truck every physics step and asks it to act when the driver presses Enter. The rules sit
# here and in core/*; nothing in this file needs a display, so tests_phase3.gd runs all of it headless.
#
# Money is integer paise. A toll is charged once per gate and per leg of a job: the event id is
# "<job>/L<leg>/<gate>", so crossing the line twice, reversing over it or reloading a save cannot charge twice,
# while the way back (a new leg) is a separate debit. All prices and sites are fictional game values.

const Data = preload("res://core/data.gd")
const RoadMap = preload("res://core/road_map.gd")
const Spec = preload("res://core/vehicle_spec.gd")
const Vehicle = preload("res://core/vehicle.gd")
const Contract = preload("res://core/contract.gd")
const Ledger = preload("res://core/ledger.gd")
const Toll = preload("res://core/toll.gd")
const Clock = preload("res://core/business_clock.gd")
const Axle = preload("res://core/axle.gd")
const Money = preload("res://core/money.gd")
const Bay = preload("res://core/bay.gd")

const SAVE_VERSION := 1
const LATE_PERCENT := 10            # a late delivery pays this much less
const REST_MINUTES := 60
const FILL_MINUTES := 6
const GATE_HALF_W := 9.0            # a gate charges a truck whose path crosses it within this distance of the centreline
const MIN_FILL_L := 0.5

var map: RoadMap
var spec: Spec
var cfg := {}
var eco := {}
var errors: Array[String] = []
var ledger := Ledger.new()
var contract := Contract.new()
var clock := Clock.new()
var job_seq := 1
var mode := "employee"
var home := "A"                     # the depot whose orders are on the board
var offer_i := 0
var leg := 0                        # counts loadings and unloadings; part of every toll event id
var fuel_seq := 0
var rest_seq := 0
var returning_empty := false
var due_min := 0                    # business minute the loaded order is due, 0 when none
var scale := 30.0                   # represented metres per driven metre (set from the legal route A to B)
var route_m := 0.0
var sites := {}                     # id -> {"kind", "bay", "rule", ...}
var gates: Array = []
var events: Array = []
var last_result := {"ok": true, "code": "", "text": ""}
var restore_error := ""
var park_timer := 0.0

# ---------------------------------------------------------------- setup
func setup(map_in: RoadMap, spec_in: Spec) -> bool:
	map = map_in
	spec = spec_in
	errors.clear()
	var d := Data.load_json("res://data/road_job.json")
	var e := Data.economy()
	if not d["ok"]:
		errors.append(String(d["error"]))
	if not e["ok"]:
		errors.append(String(e["error"]))
	if not errors.is_empty():
		return false
	cfg = d["data"]
	eco = e["data"]
	if String(cfg.get("map_id", "")) != String(map.manifest.get("map_id", "")):
		errors.append("road_job.json is for another map")
		return false
	var r := map.route(String(cfg["route"]["from"]), String(cfg["route"]["to"]))
	if not r["ok"]:
		errors.append("there is no legal route between the two depots")
		return false
	route_m = float(r["length"])
	scale = float(cfg["represented_km"]) * 1000.0 / route_m
	sites.clear()
	for id in cfg["depots"]:
		_edge_bay(String(id), cfg["depots"][id], "depot")
	_edge_bay("FUEL", cfg["fuel"], "fuel")
	var dh: Dictionary = cfg.get("dhaba", {})
	for b in map.facility.get("bays", []):
		sites[String(b["id"])] = {"id": String(b["id"]), "kind": "dhaba", "bay": Bay.from_poly(b["poly"]),
			"rule": String(dh.get("bay_rule", "service")), "y": float(map.facility.get("pad_y", 0.0))}
	_make_gates()
	clock = Clock.new()
	clock.minutes = float(cfg.get("start_minute", 480))
	home = "A"
	offer_i = 0
	_prepare(false)
	return errors.is_empty()

# A point `s` metres along edge `ei` in stored order, with the unit direction there.
func edge_at(ei: int, s: float) -> Dictionary:
	var e: Dictionary = map.edges[ei]
	var pts: PackedVector3Array = e["pts"]
	var cum: PackedFloat32Array = e["cum"]
	s = clampf(s, 0.0, float(e["len"]))
	var i := 0
	while i < pts.size() - 2 and cum[i + 1] < s:
		i += 1
	var l := cum[i + 1] - cum[i]
	var t := 0.0 if l < 0.0001 else clampf((s - cum[i]) / l, 0.0, 1.0)
	var a := pts[i]
	var b := pts[i + 1]
	var d := Vector2(b.x - a.x, b.z - a.z)
	var dir := d.normalized() if d.length() > 0.0001 else Vector2(0, -1)
	return {"p": a.lerp(b, t), "t": dir, "seg": i}

# Nearest point to `q` on any of the given edges: {"edge", "s", "d"}.
func nearest_station(edge_ids: Array, q: Vector2) -> Dictionary:
	var best := {"edge": -1, "s": 0.0, "d": INF}
	for id in edge_ids:
		var ei: int = map.edge_by_id.get(String(id), -1)
		if ei < 0:
			continue
		var pts: PackedVector3Array = map.edges[ei]["pts"]
		var cum: PackedFloat32Array = map.edges[ei]["cum"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i].x, pts[i].z)
			var ab := Vector2(pts[i + 1].x, pts[i + 1].z) - a
			var l2 := ab.length_squared()
			var t := 0.0 if l2 < 0.000001 else clampf((q - a).dot(ab) / l2, 0.0, 1.0)
			var dist := q.distance_to(a + ab * t)
			if dist < float(best["d"]):
				best = {"edge": ei, "s": float(cum[i]) + t * sqrt(l2), "d": dist}
	return best

func _edge_bay(id: String, def: Dictionary, kind: String) -> void:
	var ei: int = map.edge_by_id.get(String(def["edge"]), -1)
	if ei < 0:
		errors.append("site %s: no edge %s" % [id, def["edge"]])
		return
	var at := edge_at(ei, float(def["station_m"]))
	var p: Vector3 = at["p"]
	var t: Vector2 = at["t"]
	var left := Vector2(t.y, -t.x)
	var c := Vector2(p.x, p.z)
	var side := float(def.get("side", 1))
	var site := {"id": id, "kind": kind, "name": String(def.get("name", id)),
		"bay": Bay.make(c, t, float(def["half_len_m"]), float(def["half_w_m"])),
		"y": p.y, "rule": String(def.get("bay_rule", "depot")), "edge": ei, "left": left, "side": side,
		"building_c": c + left * side * float(def.get("building_offset_m", 13.0)), "face": -left * side}
	site["station_m"] = float(def["station_m"])
	if def.has("approach_node"):
		var e: Dictionary = map.edges[ei]
		var st := float(def["station_m"])
		if not map.nodes.has(String(def["approach_node"])) or not (String(e["to"]) == String(def["approach_node"]) or String(e["from"]) == String(def["approach_node"])):
			errors.append("site %s: approach node %s is not at an end of %s" % [id, def["approach_node"], def["edge"]])
		site["approach_node"] = String(def["approach_node"])
		site["tail_m"] = (float(e["len"]) - st) if String(e["to"]) == String(def["approach_node"]) else st
	sites[id] = site

func _make_gates() -> void:
	gates.clear()
	var tolls: Dictionary = eco.get("tolls", {})
	var by_id := {}
	for gd: Dictionary in cfg["gates"]:
		var ei := -1
		var p := Vector3.ZERO
		var t := Vector2(0, -1)
		if gd.has("edge"):
			ei = map.edge_by_id.get(String(gd["edge"]), -1)
			if ei < 0:
				errors.append("gate %s: no edge %s" % [gd["id"], gd["edge"]])
				continue
			var at := edge_at(ei, float(gd["station_m"]))
			p = at["p"]
			t = at["t"]
		else:
			var src: Dictionary = by_id.get(String(gd.get("mirror_of", "")), {})
			if src.is_empty():
				errors.append("gate %s mirrors an unknown gate" % gd["id"])
				continue
			var n := nearest_station(gd["edges"], src["origin"])
			ei = int(n["edge"])
			if ei < 0:
				errors.append("gate %s: no carriageway to mirror onto" % gd["id"])
				continue
			var at := edge_at(ei, float(n["s"]))
			p = at["p"]
			t = at["t"]
		var plaza := String(gd["plaza"])
		var g := {"id": String(gd["id"]), "plaza": plaza, "edge": ei, "origin": Vector2(p.x, p.z), "y": p.y, "dir": t,
			"left": Vector2(t.y, -t.x), "fee_paise": int(tolls.get(plaza, {}).get("fee_paise", 0))}
		if int(g["fee_paise"]) <= 0:
			errors.append("gate %s has no fee in economy.json" % gd["id"])
		by_id[g["id"]] = g
		gates.append(g)

# ---------------------------------------------------------------- orders
func offers_here() -> Array:
	var out: Array = []
	for o: Dictionary in cfg["offers"]:
		if String(o["from"]) == home:
			out.append(o)
	return out

func offer() -> Dictionary:
	var l := offers_here()
	if l.is_empty():
		return {"id": "", "job": "", "from": home, "to": home}
	return l[offer_i % l.size()]

func job_def() -> Dictionary:
	return eco.get("jobs", {}).get(String(offer().get("job", "")), {})

# Re-reads the selected order into a fresh contract in the "offered" state.
func _prepare(new_id: bool) -> void:
	if new_id:
		job_seq += 1
	var jd := job_def()
	var cd: Dictionary = eco.get("cargo", {}).get(String(jd.get("cargo", "")), {})
	contract = Contract.new()
	contract.configure(Contract.make_id(job_seq), jd, cd, mode)
	due_min = 0

func idle() -> bool:
	return contract.state == "offered"

func cycle_offer() -> bool:
	if not idle() or returning_empty:
		return _fail("busy", "Orders can only be changed before loading")
	var n := offers_here().size()
	if n < 2:
		return _fail("one_order", "Only one order is on the board here")
	offer_i = (offer_i + 1) % n
	_prepare(false)
	return _done("order", order_text())

func toggle_mode() -> bool:
	if not idle() or returning_empty:
		return _fail("busy", "Employed or owner-driver can only be changed before loading")
	mode = "owner" if mode == "employee" else "employee"
	_prepare(false)
	return _done("mode", "Now an owner-driver: you keep the freight and pay the costs" if mode == "owner" else "Now an employed driver: you earn a fee and the company pays the costs")

func order_text() -> String:
	var o := offer()
	if String(o.get("job", "")) == "":
		return "Order: drive back to Depot %s empty" % String(o["to"])
	var jd := job_def()
	var due := int(jd.get("due_minutes", 0))
	return "Order: %s    /    %s kg    /    %s%s" % [String(jd.get("name", "")), Money.group_indian(contract.cargo_kg),
		Money.to_text(contract.pay_amount()), "    /    due in %d h %02d min" % [due / 60, due % 60] if due > 0 else ""]

func goal_depot() -> String:
	if contract.is_loaded_state() or returning_empty:
		return String(offer()["to"])
	return home

# What the GPS aims for: the graph node at the end of the depot's road, the distance from it to the bay, and the bay
# itself (its road and station) for the last stretch.
func goal() -> Dictionary:
	var s: Dictionary = sites[goal_depot()]
	return {"node": String(s.get("approach_node", "")), "tail_m": float(s.get("tail_m", 0.0)), "edge": int(s["edge"]),
		"station_m": float(s["station_m"]), "name": String(s.get("name", goal_depot()))}

func wallet_paise() -> int:
	return ledger.balance("driver" if mode == "employee" else "owner")

# ---------------------------------------------------------------- acting
func _fail(code: String, text: String) -> bool:
	last_result = {"ok": false, "code": code, "text": text}
	return false

func _done(code: String, text: String) -> bool:
	last_result = {"ok": true, "code": code, "text": text}
	return true

func _rule(site: Dictionary) -> Dictionary:
	return eco.get("bay_rules", {}).get(String(site.get("rule", "depot")), {"heading_tol_deg": 8.0, "max_speed_mps": 0.2, "dwell_s": 1.5})

# Which marked bay the truck body is inside (heading checked), or {}.
func site_at(veh: Vehicle) -> Dictionary:
	for id in sites:
		var s: Dictionary = sites[id]
		var tol := float(_rule(s).get("heading_tol_deg", 8.0))
		if Bay.contains(s["bay"], veh.pos, veh.yaw, spec.width_m * 0.5, spec.length_m * 0.5, tol, 0.25 if s["kind"] == "dhaba" else 0.0):
			return s
	return {}

func interact(veh: Vehicle) -> bool:
	if absf(veh.speed) > 0.05 or not veh.parked:
		return _fail("moving", "Stop and set the parking brake with Space first")
	var site := site_at(veh)
	if site.is_empty():
		return _fail("not_in_bay", "Park inside a marked bay, straight along it, then press Enter")
	if park_timer < float(_rule(site).get("dwell_s", 0.0)):
		return _fail("dwell", "Hold still a little longer")
	match String(site["kind"]):
		"depot":
			return _depot(veh, site)
		"fuel":
			return refuel(veh)
		"dhaba":
			return meal()
	return _fail("nothing_to_do", "Nothing to do here")

func _depot(veh: Vehicle, site: Dictionary) -> bool:
	var id := String(site["id"])
	if contract.is_loaded_state():
		if String(offer()["to"]) != id:
			return _fail("wrong_depot", "This load goes to Depot %s" % String(offer()["to"]))
		return _unload(veh)
	if contract.state == "delivered":
		return _settle()
	if returning_empty:
		if String(offer()["to"]) != id:
			return _fail("wrong_depot", "You are driving back to Depot %s" % String(offer()["to"]))
		returning_empty = false
		home = id
		offer_i = 0
		_prepare(true)
		events.append({"kind": "home", "depot": id})
		return _done("home", "Back at Depot %s    /    %s" % [id, order_text()])
	if String(offer()["from"]) != id:
		return _fail("wrong_depot", "This order loads at Depot %s" % String(offer()["from"]))
	if String(offer().get("job", "")) == "":
		returning_empty = true
		leg += 1
		events.append({"kind": "empty_return"})
		return _done("empty_return", "Driving back to Depot %s empty    /    follow the GPS" % String(offer()["to"]))
	var report := Axle.check(spec, contract.cargo_kg, contract.cargo_pos_mm)
	if not report["ok_load"]:
		return _fail("axle_overload", String(report["problems"][0]))
	veh.cargo_kg = contract.cargo_kg
	veh.cargo_pos_mm = contract.cargo_pos_mm
	contract.go("accepted")
	contract.go("at_pickup")
	contract.go("loaded")
	leg += 1
	clock.advance_action(contract.id + "/load", contract.load_minutes)
	var dm := int(job_def().get("due_minutes", 0))
	due_min = int(clock.minutes) + dm if dm > 0 else 0
	events.append({"kind": "loaded", "job": contract.id})
	return _done("loaded", "Loaded %s kg    /    Front %s kg    Rear %s kg    /    to Depot %s" % [
		Money.group_indian(contract.cargo_kg), Money.group_indian(int(report["front"])), Money.group_indian(int(report["rear"])), String(offer()["to"])])

func _unload(veh: Vehicle) -> bool:
	contract.go("at_receiver")
	contract.deliver()
	veh.cargo_kg = 0
	leg += 1
	clock.advance_action(contract.id + "/unload", contract.unload_minutes)
	var late := false
	if due_min > 0 and clock.minutes > float(due_min):
		var cut := Money.round_div(contract.pay_amount() * LATE_PERCENT, 100)
		if contract.mode == "employee":
			contract.driver_fee_paise -= cut
		else:
			contract.owner_revenue_paise -= cut
		events.append({"kind": "late", "cut_paise": cut})
		late = true
	return _settle(late)

func _settle(was_late := false) -> bool:
	var jd := job_def()
	var paid_id := contract.id
	var amount := contract.pay_amount()
	var r := contract.settle(ledger, clock.stamp())
	if r["status"] == "created":
		events.append({"kind": "paid", "receipt": r["entry"]["id"], "amount_paise": amount})
		if contract.mode == "owner":
			var reserve := Money.round_div(int(jd.get("represented_km", cfg["represented_km"])) * int(eco["operating_costs"]["service_reserve_paise_per_km"]), 1)
			ledger.post(paid_id + "/reserve", "owner", -reserve, paid_id, "service reserve", clock.stamp())
		var who := "paid to the driver" if contract.mode == "employee" else "freight receipt"
		var text := "Delivery complete    /    %s %s%s" % [Money.to_text(amount), who, "    (late: 10% less)" if was_late else ""]
		home = String(offer()["to"])
		offer_i = 0
		_prepare(true)
		return _done("delivered", text)
	if r["status"] == "replayed":
		return _fail("already_paid", "This delivery is already paid")
	return _fail("payment_pending", "Delivered. Payment is pending, press Enter to retry")

func refuel(veh: Vehicle) -> bool:
	var units := int(floorf((spec.tank_l - veh.fuel_l) * 10.0))
	if float(units) / 10.0 < MIN_FILL_L:
		return _fail("tank_full", "The tank is already full")
	var price := int(cfg["fuel"]["price_paise_per_l"])
	var cost := Money.round_div(units * price, 10)
	var event_id := "%s/fuel/%02d" % [contract.id, fuel_seq + 1]
	var r := ledger.post(event_id, contract.payer(), -cost, contract.id, "diesel %.1f L" % (float(units) / 10.0), clock.stamp())
	if r["status"] != "created":
		return _fail("fuel_failed", "The fuel payment could not be recorded")
	fuel_seq += 1
	veh.fuel_l = minf(veh.fuel_l + float(units) / 10.0, spec.tank_l)
	clock.advance_action(event_id, FILL_MINUTES)
	events.append({"kind": "fuel", "litres": float(units) / 10.0, "cost_paise": cost})
	return _done("fuel", "Filled %.1f L    /    %s %s" % [float(units) / 10.0, Money.to_text(cost), "paid by the company" if contract.mode == "employee" else "paid by you"])

# True when the business clock is inside the dhaba's opening hours ("06:00-23:00" in the map's facility record).
func dhaba_open() -> bool:
	var parts := String(map.facility.get("hours", "00:00-24:00")).split("-")
	if parts.size() != 2:
		return true
	var a := parts[0].split(":")
	var b := parts[1].split(":")
	if a.size() != 2 or b.size() != 2:
		return true
	var now := fposmod(clock.minutes, 1440.0)
	return now >= float(int(a[0]) * 60 + int(a[1])) and now < float(int(b[0]) * 60 + int(b[1]))

# One meal per job. In employee mode it is the driver's own money, in owner mode a business cost.
func meal() -> bool:
	if not dhaba_open():
		return _fail("closed", "The dhaba is closed (open %s)" % String(map.facility.get("hours", "")))
	var oc: Dictionary = eco["operating_costs"]
	var event_id := contract.id + "/meal/01"
	var account := "driver" if contract.mode == "employee" else "owner"
	var r := ledger.post(event_id, account, -int(oc["meal_paise"]), contract.id, "meal at the dhaba", clock.stamp())
	if r["status"] == "replayed":
		return _fail("meal_done", "You have already eaten on this job")
	if r["status"] != "created":
		return _fail("meal_failed", "The meal could not be recorded")
	clock.advance_action(event_id, float(oc["meal_minutes"]))
	events.append({"kind": "meal", "cost_paise": int(oc["meal_paise"])})
	return _done("meal", "Meal at the dhaba    /    %s    /    %d minutes" % [Money.to_text(int(oc["meal_paise"])), int(oc["meal_minutes"])])

# Waits an hour with the truck parked. Each rest has its own id, so a retry cannot skip two hours.
func rest(veh: Vehicle) -> bool:
	if absf(veh.speed) > 0.05 or not veh.parked:
		return _fail("moving", "Stop and set the parking brake with Space first")
	rest_seq += 1
	clock.advance_action("rest/%d" % rest_seq, REST_MINUTES)
	events.append({"kind": "rest"})
	return _done("rest", "Rested one hour    /    %s" % clock.text())

# ---------------------------------------------------------------- stepping
# Call once per physics step after the truck moved. `fuel_before` is the tank before that step.
func step(dt: float, veh: Vehicle, prev: Vector2, fuel_before: float) -> void:
	var dist := veh.pos.distance_to(prev)
	clock.advance_drive(dt, dist, veh.speed, scale)
	# The pilot stands for a longer road, so the tank empties at the same rate as the clock runs.
	var burned := fuel_before - veh.fuel_l
	if burned > 0.0:
		var extra := burned * (Clock.effective_scale(scale, veh.speed) - 1.0)
		veh.fuel_l = maxf(veh.fuel_l - extra, 0.0)
	if contract.state == "loaded" and absf(veh.speed) > 0.5:
		contract.go("in_transit")
	_check_gates(prev, veh.pos)
	var limit := 0.2
	var s := site_at(veh) if veh.parked and absf(veh.speed) <= 0.2 else {}
	if not s.is_empty():
		limit = float(_rule(s).get("max_speed_mps", 0.2))
	if veh.parked and absf(veh.speed) <= limit:
		park_timer += dt
	else:
		park_timer = 0.0

func _check_gates(prev: Vector2, cur: Vector2) -> void:
	for g: Dictionary in gates:
		var o: Vector2 = g["origin"]
		var d: Vector2 = g["dir"]
		var s0 := (prev - o).dot(d)
		var s1 := (cur - o).dot(d)
		if s0 < 0.0 and s1 >= 0.0:
			if absf((((prev + cur) * 0.5) - o).dot(g["left"])) <= GATE_HALF_W:
				_charge(g)

func _charge(g: Dictionary) -> void:
	var event := {"event_id": "%s/L%d/%s" % [contract.id, leg, g["id"]], "kind": "toll_pass", "job_id": contract.id,
		"plaza": g["plaza"], "direction": "out", "fee_paise": int(g["fee_paise"]), "payer": contract.payer()}
	var r := Toll.post_event(event, ledger, clock.stamp())
	events.append({"kind": "toll", "gate": g["id"], "plaza": g["plaza"], "fee_paise": int(g["fee_paise"]),
		"status": r["status"], "receipt": String(r["entry"].get("id", ""))})

func drain_events() -> Array:
	var out := events
	events = []
	return out

# ---------------------------------------------------------------- saving
func save_dict(veh: Vehicle) -> Dictionary:
	return {
		"run_v": SAVE_VERSION, "map_id": String(cfg.get("map_id", "")),
		"x": veh.pos.x, "z": veh.pos.y, "angle": veh.yaw, "rev": veh.reverse,
		"job_seq": job_seq, "mode": mode, "home": home, "offer_i": offer_i, "leg": leg,
		"fuel_seq": fuel_seq, "rest_seq": rest_seq, "returning_empty": returning_empty, "due_min": due_min,
		"vehicle": {"fuel_l": veh.fuel_l, "odo_m": veh.odo_m, "damage": veh.damage},
		"cargo": {"kg": veh.cargo_kg, "pos_mm": veh.cargo_pos_mm},
		"contract": contract.to_dict(), "ledger": ledger.to_dict(), "clock": clock.to_dict(),
	}

static func _num(v: Variant) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(v)

# Replaces the whole run from a save dictionary, or changes nothing and returns false.
func restore(d: Dictionary, veh: Vehicle) -> bool:
	restore_error = ""
	if d.get("run_v") != SAVE_VERSION:
		restore_error = "unsupported road save version"
		return false
	if String(d.get("map_id", "")) != String(cfg.get("map_id", "")):
		restore_error = "this save is for another map"
		return false
	for k in ["x", "z", "angle"]:
		if not _num(d.get(k)):
			restore_error = "field %s is missing or not a number" % k
			return false
	for k in ["job_seq", "offer_i", "leg", "fuel_seq", "rest_seq", "due_min"]:
		if not Money.is_whole(d.get(k)) or int(d[k]) < 0:
			restore_error = "field %s is invalid" % k
			return false
	if typeof(d.get("rev")) != TYPE_BOOL or typeof(d.get("returning_empty")) != TYPE_BOOL:
		restore_error = "a flag is invalid"
		return false
	if d.get("mode") not in ["employee", "owner"] or not cfg["depots"].has(d.get("home")):
		restore_error = "mode or depot is invalid"
		return false
	var x1 := map.t_x0 + (map.t_nx - 1) * map.t_step
	var z1 := map.t_z0 + (map.t_nz - 1) * map.t_step
	if float(d["x"]) < map.t_x0 or float(d["x"]) > x1 or float(d["z"]) < map.t_z0 or float(d["z"]) > z1 or absf(float(d["angle"])) > PI + 0.01:
		restore_error = "pose is outside the map"
		return false
	var nc := Contract.new()
	var nl := Ledger.new()
	var nk := Clock.new()
	for pair in [[nc, "contract"], [nl, "ledger"], [nk, "clock"]]:
		var part: Variant = d.get(pair[1])
		if typeof(part) != TYPE_DICTIONARY or not pair[0].from_dict(part):
			restore_error = "%s: %s" % [pair[1], pair[0].error if typeof(part) == TYPE_DICTIONARY else "missing"]
			return false
	if int(d["job_seq"]) < 1 or nc.id != Contract.make_id(int(d["job_seq"])):
		restore_error = "job id does not match the job counter"
		return false
	if nl.has_event(nc.id + "/payment") != (nc.state == "settled"):
		restore_error = "payment record does not match the contract state"
		return false
	if nc.state == "settled":
		var pe := nl.entry_for(nc.id + "/payment")
		if pe["account"] != nc.payee() or pe["amount_paise"] != nc.pay_amount() or pe["id"] != nc.receipt_id:
			restore_error = "payment record does not match the contract"
			return false
	var fuel_events := 0
	for en in nl.entries:
		if String(en["event_id"]).contains("/fuel/"):
			fuel_events += 1
	if fuel_events != int(d["fuel_seq"]):
		restore_error = "fuel receipts do not match the fuel counter"
		return false
	var cargo: Variant = d.get("cargo")
	var vehicle: Variant = d.get("vehicle")
	if typeof(cargo) != TYPE_DICTIONARY or typeof(vehicle) != TYPE_DICTIONARY:
		restore_error = "vehicle or cargo section is missing"
		return false
	var on_board := nc.is_loaded_state()
	if not Money.is_whole(cargo.get("kg")) or not Money.is_whole(cargo.get("pos_mm")):
		restore_error = "cargo section is invalid"
		return false
	if int(cargo["kg"]) != (nc.cargo_kg if on_board else 0) or (on_board and int(cargo["pos_mm"]) != nc.cargo_pos_mm):
		restore_error = "cargo on board does not match the contract"
		return false
	if on_board and not Axle.check(spec, nc.cargo_kg, nc.cargo_pos_mm)["ok_load"]:
		restore_error = "saved load breaks an axle limit"
		return false
	if on_board and not nk.actions.has(nc.id + "/load"):
		restore_error = "loading time was not recorded"
		return false
	for k in ["fuel_l", "odo_m", "damage"]:
		if not _num(vehicle.get(k)) or vehicle[k] < 0.0:
			restore_error = "vehicle field %s is invalid" % k
			return false
	if vehicle["fuel_l"] > spec.tank_l or vehicle["damage"] > 1.0:
		restore_error = "vehicle field is out of range"
		return false
	# Everything checked: apply in one go. The board is rebuilt for the saved depot and order.
	contract = nc
	ledger = nl
	clock = nk
	job_seq = int(d["job_seq"])
	mode = String(d["mode"])
	home = String(d["home"])
	offer_i = int(d["offer_i"])
	leg = int(d["leg"])
	fuel_seq = int(d["fuel_seq"])
	rest_seq = int(d["rest_seq"])
	returning_empty = bool(d["returning_empty"])
	due_min = int(d["due_min"])
	veh.pos = Vector2(float(d["x"]), float(d["z"]))
	veh.yaw = float(d["angle"])
	veh.reverse = bool(d["rev"])
	veh.cargo_pos_mm = nc.cargo_pos_mm
	veh.cargo_kg = int(cargo["kg"])
	veh.fuel_l = float(vehicle["fuel_l"])
	veh.odo_m = float(vehicle["odo_m"])
	veh.damage = float(vehicle["damage"])
	veh.rest()
	park_timer = 0.0
	events = []
	return true
