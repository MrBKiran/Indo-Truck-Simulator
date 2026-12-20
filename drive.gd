extends RefCounted
# Facade for one practice run: the vehicle, the freight contract, the ledger, the toll plaza and
# the clocks. The yard scene talks only to this class. The rules live in res://core and are
# tested without a display. Public names from the starter (pos, yaw, speed, wheel, reverse, parked,
# job, pay, step, interact, shift, in_bay, save_dict, restore) keep their meaning.

const Data = preload("res://core/data.gd")
const Spec = preload("res://core/vehicle_spec.gd")
const Vehicle = preload("res://core/vehicle.gd")
const Ledger = preload("res://core/ledger.gd")
const Contract = preload("res://core/contract.gd")
const Toll = preload("res://core/toll.gd")
const Clock = preload("res://core/business_clock.gd")
const Axle = preload("res://core/axle.gd")
const Collision = preload("res://core/collision.gd")
const Money = preload("res://core/money.gd")

# Synthetic flat yard. x is east, y is south on this plane.
const PICKUP := Vector2(-3.5, 104)
const DELIVERY := Vector2(-3.5, -104)
const BAY_HALF := Vector2(3.5, 9.0)
const LIMIT_X := 14.0
const LIMIT_Z := 124.0
const SAVE_VERSION := 2
const CARGO_STEP_MM := 250

var veh: Vehicle
var spec: Spec
var ledger := Ledger.new()
var contract := Contract.new()
var toll := Toll.new()
var clock := Clock.new()
var job_seq := 1
var knocked: Array[String] = []          # soft obstacles (cones) already hit
var last_result := {"ok": true, "code": "", "text": ""}
var restore_error := ""
var data_errors: Array[String] = []
var events: Array = []                   # things the HUD may announce, drained by the yard
var park_timer := 0.0                    # seconds held still and parked
var _scale := 1.0
var _bay_rules := {}
var _economy := {}
var _yard := {}

# Starter-compatible views of the underlying state.
var pos: Vector2:
	get: return veh.pos
	set(v): veh.pos = v
var yaw: float:
	get: return veh.yaw
	set(v): veh.yaw = v
var speed: float:
	get: return veh.speed
	set(v): veh.speed = v
var wheel: float:
	get: return veh.wheel
	set(v): veh.wheel = v
var reverse: bool:
	get: return veh.reverse
	set(v): veh.reverse = v
var parked: bool:
	get: return veh.parked
	set(v): veh.parked = v
# 0 at the pickup, 1 carrying the load, 2 delivered and paid (or at least delivered).
var job: int:
	get:
		match contract.state:
			"loaded", "in_transit", "at_receiver":
				return 1
			"delivered", "settled":
				return 2
		return 0
# Driver fee received so far, whole rupees (the starter's field). The ledger holds the truth in paise.
var pay: int:
	get: return ledger.net_for_job(contract.id, contract.payee()) / Money.PER_RUPEE

func _init(job_seq_in: int = 1, mode: String = "") -> void:
	var eco := Data.economy()
	var yd := Data.yard()
	if not eco["ok"]:
		data_errors.append(eco["error"])
	if not yd["ok"]:
		data_errors.append(yd["error"])
	_economy = eco["data"]
	_yard = yd["data"]
	spec = Spec.load_default(String(_yard.get("truck", "rigid_4x2_unbranded")))
	data_errors.append_array(spec.errors)
	veh = Vehicle.new(spec)
	veh.pos = PICKUP
	veh.speed_limit = float(_yard.get("speed_limit_mps", 11.0))
	veh.reverse_limit = float(_yard.get("reverse_limit_mps", 3.5))
	_scale = float(_yard.get("business_scale", 1.0))
	_bay_rules = _economy.get("bay_rules", {})
	var toll_id := String(_yard.get("toll", "Y1"))
	toll.configure(toll_id, _economy.get("tolls", {}).get(toll_id, {}))
	var job_def: Dictionary = _economy.get("jobs", {}).get(String(_yard.get("job", "yard_tutorial")), {})
	var cargo_def: Dictionary = _economy.get("cargo", {}).get(String(job_def.get("cargo", "")), {})
	job_seq = job_seq_in
	contract.configure(Contract.make_id(job_seq), job_def, cargo_def, mode)
	contract.go("accepted")
	contract.go("at_pickup")

func attach_world(world: Collision) -> void:
	veh.world = world
	for id in knocked:
		world.remove_box(id)

func bay_rule() -> Dictionary:
	return _bay_rules.get(contract.bay_rule, {"heading_tol_deg": 10.0, "max_speed_mps": 0.2, "dwell_s": 0.0})

# True when the whole truck is inside the bay rectangle and straight enough for this contract's rule.
func in_bay(center: Vector2) -> bool:
	var err := absf(yaw)
	if err > PI * 0.5:
		err = PI - err
	if rad_to_deg(err) > float(bay_rule().get("heading_tol_deg", 10.0)):
		return false
	return Collision.body_inside_rect(pos, yaw, spec.width_m * 0.5, spec.length_m * 0.5, center, BAY_HALF)

func shift() -> void:
	veh.toggle_reverse()

# Moves the cargo along the deck before loading. Returns false once the goods are on board.
func adjust_cargo(delta_mm: int) -> bool:
	if contract.state != "at_pickup":
		return false
	contract.cargo_pos_mm = clampi(contract.cargo_pos_mm + delta_mm, 0, spec.wheelbase_mm())
	return true

# Axle report for the cargo as it is (when loaded) or as it would be (before loading).
func axle_report() -> Dictionary:
	var kg := veh.cargo_kg if contract.is_loaded_state() else contract.cargo_kg
	return Axle.check(spec, kg, contract.cargo_pos_mm)

func _fail(code: String, text: String) -> bool:
	last_result = {"ok": false, "code": code, "text": text}
	return false

func _done(code: String, text: String) -> bool:
	last_result = {"ok": true, "code": code, "text": text}
	return true

# Loads at the pickup bay or unloads and settles at the receiving bay. Returns true on success.
func interact() -> bool:
	if absf(veh.speed) > 0.05 or not veh.parked:
		return _fail("moving", "Stop and set the parking brake with Space first")
	var rule := bay_rule()
	match contract.state:
		"at_pickup":
			if not in_bay(PICKUP):
				return _fail("not_in_bay", "Stop inside the matching bay and set the parking brake with Space")
			if park_timer < float(rule.get("dwell_s", 0.0)):
				return _fail("dwell", "Hold still a little longer")
			var report := axle_report()
			if not report["ok_load"]:
				return _fail("axle_overload", String(report["problems"][0]) + ". Move the load with , and .")
			veh.cargo_kg = contract.cargo_kg
			veh.cargo_pos_mm = contract.cargo_pos_mm
			contract.go("loaded")
			clock.advance_action(contract.id + "/load", contract.load_minutes)
			events.append({"kind": "loaded"})
			return _done("loaded", "Loaded %s kg    /    Front %s kg    Rear %s kg" % [Money.group_indian(contract.cargo_kg), Money.group_indian(report["front"]), Money.group_indian(report["rear"])])
		"loaded", "in_transit":
			if not in_bay(DELIVERY):
				return _fail("not_in_bay", "Stop inside the matching bay and set the parking brake with Space")
			if park_timer < float(rule.get("dwell_s", 0.0)):
				return _fail("dwell", "Hold still a little longer")
			contract.go("at_receiver")
			contract.deliver()
			veh.cargo_kg = 0
			clock.advance_action(contract.id + "/unload", contract.unload_minutes)
			return _settle()
		"delivered":
			return _settle()
	return _fail("nothing_to_do", "Nothing to do here")

func _settle() -> bool:
	var r := contract.settle(ledger, clock.stamp())
	if r["status"] == "created":
		events.append({"kind": "paid", "receipt": r["entry"]["id"]})
		var who := "paid to the driver" if contract.mode == "employee" else "freight receipt"
		return _done("delivered", "Delivery complete    /    %s %s" % [Money.to_text(contract.pay_amount()), who])
	if r["status"] == "replayed":
		return _fail("already_paid", "This delivery is already paid")
	return _fail("payment_pending", "Delivered. Payment is pending, press Enter to retry")

func step(dt: float, throttle: float, braking: float, steer: float) -> void:
	var prev := veh.pos
	veh.step(dt, throttle, braking, steer)
	if absf(veh.pos.x) > LIMIT_X or absf(veh.pos.y) > LIMIT_Z:
		veh.pos = prev
		veh.speed = 0.0
	clock.advance_drive(dt, veh.pos.distance_to(prev), veh.speed, _scale)
	if contract.state == "loaded" and absf(veh.speed) > 0.5:
		contract.go("in_transit")
	var crossing := toll.update(prev.y, veh.pos.y, contract.id, contract.payer(), ledger, clock.stamp())
	if not crossing.is_empty() and crossing["result"]["status"] == "created":
		events.append({"kind": "toll", "plaza": toll.plaza_id, "fee_paise": toll.fee_paise,
			"payer": contract.payer(), "receipt": crossing["result"]["entry"]["id"], "direction": crossing["event"]["direction"]})
	for e in veh.drain_events():
		if e["kind"] == "soft_hit":
			knocked.append(String(e["id"]))
		events.append(e)
	_update_dwell(dt)

func _update_dwell(dt: float) -> void:
	var limit := float(bay_rule().get("max_speed_mps", 0.2))
	if veh.parked and absf(veh.speed) <= limit:
		park_timer += dt
	else:
		park_timer = 0.0

func drain_events() -> Array:
	var out := events
	events = []
	return out

func save_dict() -> Dictionary:
	return {
		"v": SAVE_VERSION, "map_id": String(_yard.get("map_id", "yard-1")),
		"x": veh.pos.x, "z": veh.pos.y, "angle": veh.yaw, "rev": veh.reverse,
		"job": job, "paid": pay, "job_seq": job_seq,
		"vehicle": {"fuel_l": veh.fuel_l, "odo_m": veh.odo_m, "damage": veh.damage},
		"cargo": {"kg": veh.cargo_kg, "pos_mm": veh.cargo_pos_mm},
		"contract": contract.to_dict(), "ledger": ledger.to_dict(),
		"toll": toll.to_dict(), "clock": clock.to_dict(), "knocked": knocked.duplicate(),
	}

static func _num(v: Variant) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(v)

# Upgrades a starter (version 1) save to the current layout, or returns {} if it is not valid.
func _migrate_v1(d: Dictionary) -> Dictionary:
	for k in ["x", "z", "angle", "job", "paid"]:
		if not _num(d.get(k)):
			return {}
	if typeof(d.get("rev")) != TYPE_BOOL or int(d["job"]) not in [0, 1, 2]:
		return {}
	if d["paid"] != (900 if int(d["job"]) == 2 else 0):
		return {}
	var base: Dictionary = get_script().new().save_dict()
	base["x"] = d["x"]
	base["z"] = d["z"]
	base["angle"] = d["angle"]
	base["rev"] = d["rev"]
	base["job"] = int(d["job"])
	base["paid"] = int(d["paid"])
	var c: Dictionary = base["contract"]
	if int(d["job"]) >= 1:
		c["state"] = "in_transit" if int(d["job"]) == 1 else "settled"
		base["cargo"] = {"kg": c["cargo_kg"] if int(d["job"]) == 1 else 0, "pos_mm": c["cargo_pos_mm"]}
		base["clock"]["actions"][c["id"] + "/load"] = c["load_minutes"]
		base["clock"]["minutes"] += c["load_minutes"]
	if int(d["job"]) == 2:
		c["delivered_proof"] = c["id"] + "/delivery"
		c["receipt_id"] = "L000001"
		base["clock"]["actions"][c["id"] + "/unload"] = c["unload_minutes"]
		base["clock"]["minutes"] += c["unload_minutes"]
		base["ledger"] = {"v": 1, "conflicts": 0, "entries": [{
			"id": "L000001", "event_id": c["id"] + "/payment", "account": "driver",
			"amount_paise": c["driver_fee_paise"], "job_id": c["id"], "clock": 0,
			"reason": "freight payment", "policy_version": 1}]}
	return base

# Replaces the whole run from a save dictionary, or changes nothing and returns false.
func restore(data: Dictionary) -> bool:
	restore_error = ""
	var d := data
	if data.get("v") == 1:
		d = _migrate_v1(data)
		if d.is_empty():
			restore_error = "starter save is not valid"
			return false
	if d.get("v") != SAVE_VERSION:
		restore_error = "unsupported save version"
		return false
	for k in ["x", "z", "angle", "job", "paid", "job_seq"]:
		if not _num(d.get(k)):
			restore_error = "field %s is missing or not a number" % k
			return false
	if typeof(d.get("rev")) != TYPE_BOOL:
		restore_error = "field rev is invalid"
		return false
	var p := Vector2(d["x"], d["z"])
	if absf(p.x) > LIMIT_X or absf(p.y) > LIMIT_Z or absf(d["angle"]) > PI + 0.01:
		restore_error = "pose is outside the yard"
		return false
	var nc := Contract.new()
	var nl := Ledger.new()
	var nt := Toll.new()
	var nk := Clock.new()
	nt.plaza_id = toll.plaza_id
	for pair in [[nc, "contract"], [nl, "ledger"], [nt, "toll"], [nk, "clock"]]:
		var part: Variant = d.get(pair[1])
		if typeof(part) != TYPE_DICTIONARY or not pair[0].from_dict(part):
			restore_error = "%s: %s" % [pair[1], pair[0].error if typeof(part) == TYPE_DICTIONARY else "missing"]
			return false
	if int(d["job_seq"]) < 1 or nc.id != Contract.make_id(int(d["job_seq"])):
		restore_error = "job id does not match the job counter"
		return false
	var paid_event := nc.id + "/payment"
	if nl.has_event(paid_event) != (nc.state == "settled"):
		restore_error = "payment record does not match the contract state"
		return false
	if nc.state == "settled":
		var pe := nl.entry_for(paid_event)
		if pe["account"] != nc.payee() or pe["amount_paise"] != nc.pay_amount() or pe["id"] != nc.receipt_id:
			restore_error = "payment record does not match the contract"
			return false
	var expected_job := 0
	if nc.state in ["loaded", "in_transit", "at_receiver"]:
		expected_job = 1
	elif nc.state in ["delivered", "settled"]:
		expected_job = 2
	var expected_pay: int = nl.net_for_job(nc.id, nc.payee()) / Money.PER_RUPEE
	if int(d["job"]) != expected_job or int(d["paid"]) != expected_pay:
		restore_error = "job summary does not match the ledger"
		return false
	if nl.count_prefix("%s/%s/" % [nc.id, nt.plaza_id]) != nt.seq:
		restore_error = "toll receipts do not match the toll counter"
		return false
	var cargo: Variant = d.get("cargo")
	var vehicle: Variant = d.get("vehicle")
	var knocked_in: Variant = d.get("knocked")
	if typeof(cargo) != TYPE_DICTIONARY or typeof(vehicle) != TYPE_DICTIONARY or typeof(knocked_in) != TYPE_ARRAY:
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
	if nc.state in ["delivered", "settled"] and not nk.actions.has(nc.id + "/unload"):
		restore_error = "unloading time was not recorded"
		return false
	for k in ["fuel_l", "odo_m", "damage"]:
		if not _num(vehicle.get(k)) or vehicle[k] < 0.0:
			restore_error = "vehicle field %s is invalid" % k
			return false
	if vehicle["fuel_l"] > spec.tank_l or vehicle["damage"] > 1.0:
		restore_error = "vehicle field is out of range"
		return false
	var ids: Array[String] = []
	for k in knocked_in:
		if typeof(k) != TYPE_STRING:
			restore_error = "knocked list is invalid"
			return false
		ids.append(k)
	if veh.world != null:
		var probe := Collision.new()
		probe.boxes = veh.world.boxes.duplicate()
		for k in ids:
			for i in range(probe.boxes.size() - 1, -1, -1):
				if probe.boxes[i]["id"] == k:
					probe.boxes.remove_at(i)
		if not probe.query(p, float(d["angle"]), spec.width_m * 0.5, spec.length_m * 0.5).is_empty():
			restore_error = "saved pose is inside an obstacle"
			return false
	# Everything checked: apply in one go.
	contract = nc
	ledger = nl
	toll = nt
	clock = nk
	job_seq = int(d["job_seq"])
	knocked = ids
	veh.pos = p
	veh.yaw = float(d["angle"])
	veh.reverse = d["rev"]
	veh.cargo_pos_mm = nc.cargo_pos_mm
	veh.cargo_kg = int(cargo["kg"])
	veh.fuel_l = float(vehicle["fuel_l"])
	veh.odo_m = float(vehicle["odo_m"])
	veh.damage = float(vehicle["damage"])
	veh.rest()
	park_timer = 0.0
	events = []
	return true
