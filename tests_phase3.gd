extends SceneTree
# Phase 3 tests: the first complete delivery on the NH 48 pilot (orders, depots, tolls, fuel, dhaba, saving), GPS
# guidance, day and night, the weather sequence and ambient traffic. Headless:
#   Godot_v4.8-stable_win64_console.exe --headless --path <project> --script res://tests_phase3.gd
# Pure data and physics only. What the road LOOKS like and how fast it draws are checked by tools/road_shot.gd and
# tools/road_bench.gd on a real display.

const RoadMap = preload("res://core/road_map.gd")
const RoadRun = preload("res://core/road_run.gd")
const RoadGround = preload("res://core/road_ground.gd")
const Autodrive = preload("res://core/autodrive.gd")
const Vehicle = preload("res://core/vehicle.gd")
const Spec = preload("res://core/vehicle_spec.gd")
const Collision = preload("res://core/collision.gd")
const Bay = preload("res://core/bay.gd")
const Gps = preload("res://core/gps.gd")
const DayNight = preload("res://core/day_night.gd")
const Weather = preload("res://core/weather.gd")
const Traffic = preload("res://core/traffic.gd")
const Economy = preload("res://core/economy.gd")
const Axle = preload("res://core/axle.gd")
const Data = preload("res://core/data.gd")
const Controls = preload("res://core/controls.gd")
const SaveStore = preload("res://core/save_store.gd")

const DT := 1.0 / 60.0

var failures := 0
var checks := 0
var map: RoadMap
var spec: Spec

func check(ok: bool, title: String) -> void:
	checks += 1
	if ok:
		print("PASS ", title)
	else:
		failures += 1
		printerr("FAIL ", title)

func near(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	map = RoadMap.new()
	map.load_map()
	spec = Spec.load_default("rigid_4x2_unbranded")
	if not map.ok:
		check(false, "the compiled map loads: " + map.error)
	else:
		test_bay()
		test_data()
		test_setup()
		test_orders_and_loading()
		test_tolls()
		test_delivery_employee()
		test_delivery_owner()
		test_fuel_and_meal()
		test_clock_and_scale()
		test_save_restore()
		test_gps()
		test_day_night()
		test_weather()
		test_traffic()
		test_controls()
		test_full_drive()
		await test_scene()
	print(checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)

# ---------------------------------------------------------------- helpers
func new_run(mode := "employee") -> RoadRun:
	var r := RoadRun.new()
	var ok := r.setup(map, spec)
	if not ok:
		printerr("setup errors: ", r.errors)
	if mode != "employee":
		r.toggle_mode()
	return r

func new_truck() -> Vehicle:
	return Vehicle.new(spec)

# Puts the truck at rest inside a site's bay, parked, straight along the bay, with the dwell time served.
func park_in(r: RoadRun, v: Vehicle, site_id: String, flip := false) -> void:
	var s: Dictionary = r.sites[site_id]
	var b: Dictionary = s["bay"]
	var axis: Vector2 = b["f"]
	if flip:
		axis = -axis
	v.pos = b["c"]
	v.yaw = atan2(-axis.x, -axis.y)
	v.speed = 0.0
	v.parked = true
	r.park_timer = 9.0

func ledger_sum(r: RoadRun) -> int:
	var t := 0
	for e in r.ledger.entries:
		t += int(e["amount_paise"])
	return t

func cross_gate(r: RoadRun, id: String, backwards := false) -> void:
	for g: Dictionary in r.gates:
		if g["id"] == id:
			var o: Vector2 = g["origin"]
			var d: Vector2 = g["dir"]
			var a := o - d * 2.0
			var b := o + d * 2.0
			if backwards:
				r._check_gates(b, a)
			else:
				r._check_gates(a, b)
			return
	check(false, "gate %s exists" % id)

func col_dist(a: Color, b: Color) -> float:
	return sqrt(pow(a.r - b.r, 2.0) + pow(a.g - b.g, 2.0) + pow(a.b - b.b, 2.0))

func money_text(p: int) -> String:
	return "INR %d.%02d" % [p / 100, absi(p) % 100]

# ---------------------------------------------------------------- bays
func test_bay() -> void:
	var b := Bay.make(Vector2(10, 20), Vector2(0, -1), 8.5, 3.4)
	var yaw_n := 0.0                                       # facing north: forward = (0, -1)
	check(Bay.contains(b, Vector2(10, 20), yaw_n, 1.25, 4.5, 8.0), "BAY 01 a truck centred and straight in the bay is inside")
	check(Bay.contains(b, Vector2(10, 20), PI, 1.25, 4.5, 8.0), "BAY 02 the bay is used from either direction")
	check(not Bay.contains(b, Vector2(10, 27), yaw_n, 1.25, 4.5, 8.0), "BAY 03 7 m too far along puts a corner outside")
	check(not Bay.contains(b, Vector2(14.5, 20), yaw_n, 1.25, 4.5, 8.0), "BAY 04 4.5 m to the side is outside")
	check(not Bay.contains(b, Vector2(10, 20), deg_to_rad(15.0), 1.25, 4.5, 8.0), "BAY 05 15 degrees off the axis fails an 8 degree rule")
	check(Bay.contains(b, Vector2(10, 20), deg_to_rad(15.0), 1.25, 4.5, 20.0), "BAY 06 the same pose passes a looser 20 degree rule")
	var p := Bay.from_poly([[1.87, 290.09], [-2.1, 290.58], [-4.09, 274.71], [-0.12, 274.21]])
	check(near(p["hl"], 8.0, 0.3) and near(p["hw"], 2.0, 0.2), "BAY 07 the dhaba through-bay polygon becomes a 16 x 4 m rectangle (%.1f x %.1f)" % [p["hl"] * 2.0, p["hw"] * 2.0])
	check(near(Bay.heading_error_deg(0.0, Vector2(0, -1)), 0.0, 0.01) and near(Bay.heading_error_deg(PI, Vector2(0, -1)), 0.0, 0.01) and near(Bay.heading_error_deg(PI * 0.5, Vector2(0, -1)), 90.0, 0.01), "BAY 08 heading error is 0 either way round and 90 square across")

# ---------------------------------------------------------------- data
func test_data() -> void:
	var e := Data.economy()
	var d := Data.load_json("res://data/road_job.json")
	check(bool(e["ok"]) and bool(d["ok"]), "DATA 01 economy.json and road_job.json parse")
	var eco: Dictionary = e["data"]
	var cfg: Dictionary = d["data"]
	var bad: Array = []
	for o: Dictionary in cfg["offers"]:
		var job := String(o["job"])
		if job == "":
			continue
		if not eco["jobs"].has(job):
			bad.append("no job " + job)
			continue
		var jd: Dictionary = eco["jobs"][job]
		if not eco["cargo"].has(jd["cargo"]):
			bad.append("no cargo for " + job)
			continue
		var kg := int(eco["cargo"][jd["cargo"]]["kg"])
		if not Axle.check(spec, kg, 3500)["ok_load"]:
			bad.append("axle overload " + job)
		if int(jd["driver_fee_paise"]) <= 0 or int(jd["owner_revenue_paise"]) <= int(jd["driver_fee_paise"]):
			bad.append("fee " + job)
		if int(jd.get("due_minutes", 0)) <= 0:
			bad.append("due " + job)
	check(bad.is_empty(), "DATA 02 every order has a job, a cargo that passes the axle check at the default position and a deadline " + str(bad))
	check(int(eco["tolls"]["T1"]["fee_paise"]) == 18000 and int(eco["tolls"]["T2"]["fee_paise"]) == 22000, "DATA 03 the two fictional tolls are INR 180 and INR 220")
	var j: Dictionary = eco["jobs"]["nh48_spares"]
	var r: Dictionary = eco["jobs"]["nh48_steel_return"]
	var oc: Dictionary = eco["operating_costs"]
	var out := Economy.leg_contribution_paise(int(j["owner_revenue_paise"]), 120000, 4000, 40000, int(oc["meal_paise"]), int(oc["diesel_paise_per_l"]), int(oc["service_reserve_paise_per_km"]))
	var back := Economy.leg_contribution_paise(int(r["owner_revenue_paise"]), 120000, 4000, 40000, 0, int(oc["diesel_paise_per_l"]), int(oc["service_reserve_paise_per_km"]))
	check(out == 442000 and out + back == 746000, "DATA 04 the jobs reproduce the design document's owner fixture (INR 4,420 out, INR 7,460 with a loaded return)")

func test_setup() -> void:
	var r := new_run()
	check(r.errors.is_empty(), "SETUP 01 the run builds from the map and the data with no errors " + str(r.errors))
	check(r.sites.has("A") and r.sites.has("B") and r.sites.has("FUEL") and r.sites.has("F1_bay_t1"), "SETUP 02 both depots, the fuel bay and the dhaba bays exist")
	check(r.gates.size() == 4, "SETUP 03 four toll gates (two plazas, both carriageways)")
	check(r.route_m > 3400.0 and r.route_m < 3900.0 and near(r.scale, 120000.0 / r.route_m, 0.001), "SETUP 04 the legal route between the depots is %.0f m and stands for 120 km (scale %.1f)" % [r.route_m, r.scale])
	var ok_ground := true
	for id in ["A", "B", "FUEL"]:
		var s: Dictionary = r.sites[id]
		var c: Vector2 = (s["bay"] as Dictionary)["c"]
		var g := map.surface(c.x, c.y, NAN, -1)
		if not bool(g["road"]):
			ok_ground = false
	check(ok_ground, "SETUP 05 every site's bay centre lies on the road surface")
	ok_ground = true
	for g: Dictionary in r.gates:
		var gc := map.surface((g["origin"] as Vector2).x, (g["origin"] as Vector2).y, NAN, -1)
		if not bool(gc["road"]):
			ok_ground = false
	check(ok_ground, "SETUP 06 every toll gate stands on a carriageway")
	var t1n: Dictionary = {}
	var t1s: Dictionary = {}
	for g: Dictionary in r.gates:
		if g["id"] == "T1N":
			t1n = g
		if g["id"] == "T1S":
			t1s = g
	check(not t1n.is_empty() and not t1s.is_empty() and (t1n["origin"] as Vector2).distance_to(t1s["origin"]) < 80.0 and (t1n["dir"] as Vector2).dot(t1s["dir"]) < -0.9, "SETUP 07 the southbound gate mirrors the northbound one and faces the other way")

# ---------------------------------------------------------------- orders and loading
func test_orders_and_loading() -> void:
	var r := new_run()
	var v := new_truck()
	check(r.idle() and r.home == "A" and r.offers_here().size() == 3, "ORD 01 Depot A offers three orders and nothing is loaded")
	var first := r.contract.id
	check(r.cycle_offer() and r.offer()["id"] == "cement" and r.contract.cargo_kg == 9000, "ORD 02 J changes the order before loading (cement, 9,000 kg)")
	r.cycle_offer()
	r.cycle_offer()
	check(r.offer()["id"] == "spares" and r.contract.id == first, "ORD 03 cycling through the board does not use up a job id")
	v.parked = false
	v.speed = 3.0
	check(not r.interact(v) and r.last_result["code"] == "moving", "LOAD 01 you cannot load while moving")
	v.speed = 0.0
	v.parked = true
	v.pos = Vector2(0, 0)
	r.park_timer = 9.0
	check(not r.interact(v) and r.last_result["code"] == "not_in_bay", "LOAD 02 you cannot load outside a bay")
	park_in(r, v, "A")
	r.park_timer = 0.2
	check(not r.interact(v) and r.last_result["code"] == "dwell", "LOAD 03 the bay needs the truck to settle first")
	r.park_timer = 9.0
	var t0 := r.clock.minutes
	check(r.interact(v) and r.contract.state == "loaded" and v.cargo_kg == r.contract.cargo_kg, "LOAD 04 parked in the bay, Enter loads the order")
	check(near(r.clock.minutes - t0, float(r.contract.load_minutes), 0.001), "LOAD 05 loading takes the job's %d minutes" % r.contract.load_minutes)
	check(r.due_min == int(r.clock.minutes) + int(r.job_def()["due_minutes"]), "LOAD 06 the deadline counts from the end of loading")
	check(not r.interact(v) and r.last_result["code"] == "wrong_depot", "LOAD 07 pressing Enter again at the pickup does not load or pay anything")
	check(r.leg == 1, "ORD 05 loading is leg 1 of the job")
	check(not r.cycle_offer() and not r.toggle_mode(), "ORD 04 orders and mode are locked once loaded")
	var r2 := new_run()
	var v2 := new_truck()
	park_in(r2, v2, "A")
	r2.contract.cargo_kg = 10000
	check(not r2.interact(v2) and r2.last_result["code"] == "axle_overload" and r2.contract.state == "offered" and v2.cargo_kg == 0, "AXLE 01 a 10,000 kg load is refused at the depot and nothing changes (" + String(r2.last_result["text"]) + ")")

# ---------------------------------------------------------------- tolls
func test_tolls() -> void:
	var r := new_run()
	var v := new_truck()
	park_in(r, v, "A")
	r.interact(v)
	var id := r.contract.id
	check(r.ledger.balance("employer") == 0, "TOLL 00 nothing is charged before a gate")
	cross_gate(r, "T1N")
	check(r.ledger.balance("employer") == -18000 and r.ledger.count_prefix(id + "/L1/T1N") == 1, "TOLL 01 crossing the first gate debits INR 180 once to the employer")
	cross_gate(r, "T1N", true)
	cross_gate(r, "T1N")
	check(r.ledger.balance("employer") == -18000 and r.ledger.count_prefix(id + "/L1/T1N") == 1, "TOLL 02 reversing over the line and crossing again does not charge a second time")
	var statuses: Array = []
	for ev: Dictionary in r.events:
		if ev["kind"] == "toll":
			statuses.append(String(ev["status"]))
	check(statuses == ["created", "replayed"], "TOLL 03 the replayed crossing is reported as a replay, not a charge " + str(statuses))
	cross_gate(r, "T2N")
	check(r.ledger.balance("employer") == -40000 and r.ledger.count_prefix(id + "/L1/") == 2, "TOLL 04 the second gate adds INR 220 (total INR 400)")
	# A crossing well to the side of the carriageway is another road, not the gate.
	var g: Dictionary = r.gates[0]
	var o: Vector2 = g["origin"]
	var d: Vector2 = g["dir"]
	var l: Vector2 = g["left"]
	var before := r.ledger.count()
	r._check_gates(o + l * 30.0 - d * 2.0, o + l * 30.0 + d * 2.0)
	check(r.ledger.count() == before, "TOLL 05 a crossing 30 m off the carriageway is not charged")
	# Saving and loading between gates must not charge again.
	var snap := JSON.parse_string(JSON.stringify(r.save_dict(v))) as Dictionary
	var r2 := new_run()
	var v2 := new_truck()
	check(r2.restore(snap, v2), "TOLL 06 the save loads (" + r2.restore_error + ")")
	cross_gate(r2, "T1N")
	cross_gate(r2, "T2N")
	check(r2.ledger.balance("employer") == -40000 and r2.ledger.count() == r.ledger.count(), "TOLL 07 after a reload the same gates do not charge again")
	# A new job on the way back is a separate debit.
	var r3 := new_run()
	var v3 := new_truck()
	park_in(r3, v3, "A")
	r3.interact(v3)
	cross_gate(r3, "T1N")
	park_in(r3, v3, "B")
	r3.interact(v3)
	var j2 := r3.contract.id
	check(j2 != id and r3.ledger.balance("employer") == -18000, "TOLL 08 a delivered job's tolls stay on that job and the next job starts clean")
	cross_gate(r3, "T1S")
	check(r3.ledger.balance("employer") == -36000 and r3.ledger.count_prefix(j2 + "/") == 1, "TOLL 09 the southbound gate on the way back is its own debit under the new job")

# ---------------------------------------------------------------- deliveries
func test_delivery_employee() -> void:
	var r := new_run()
	var v := new_truck()
	park_in(r, v, "A")
	r.interact(v)
	var id := r.contract.id
	cross_gate(r, "T1N")
	cross_gate(r, "T2N")
	r.clock.minutes += 100.0
	park_in(r, v, "B")
	check(r.interact(v), "DEL 01 Enter at Depot B unloads and pays (" + String(r.last_result["text"]) + ")")
	var e := r.ledger.entry_for(id + "/payment")
	check(e.get("account") == "driver" and int(e.get("amount_paise", 0)) == 90000, "DEL 02 the driver is paid the INR 900 fee once")
	check(r.ledger.balance("driver") == 90000 and r.ledger.balance("employer") == -40000, "DEL 03 employee mode: the driver keeps INR 900, the employer pays the INR 400 tolls")
	check(v.cargo_kg == 0 and r.contract.id != id and r.contract.state == "offered" and r.home == "B", "DEL 04 the truck is empty and a fresh job is on the board at Depot B")
	var count := r.ledger.count()
	var again := r.ledger.post(id + "/payment", "driver", 90000, id, "freight payment", 0)
	check(again["status"] == "replayed" and r.ledger.count() == count and r.ledger.balance("driver") == 90000, "DEL 05 a second payment for the same delivery id is a replay, not money")
	check(r.ledger.count_prefix(id + "/payment") == 1 and ledger_sum(r) == r.ledger.balance("driver") + r.ledger.balance("employer"), "DEL 06 the books add up")
	# Late delivery: 10 percent less, in whole paise.
	var r2 := new_run()
	var v2 := new_truck()
	park_in(r2, v2, "A")
	r2.interact(v2)
	r2.clock.minutes += 600.0
	park_in(r2, v2, "B")
	r2.interact(v2)
	check(r2.ledger.balance("driver") == 81000, "DEL 07 a delivery after the deadline pays 10 percent less (INR 810)")
	# The return choice: steel back to A, or the empty run.
	check(r.offers_here().size() == 2 and r.offer()["id"] == "steel_return", "DEL 08 at Depot B the board offers steel for the way back or an empty return")
	park_in(r, v, "B", true)
	check(r.interact(v) and r.contract.state == "loaded" and r.offer()["id"] == "steel_return", "DEL 09 the return load is taken at Depot B")
	park_in(r, v, "A")
	check(r.interact(v) and r.ledger.balance("driver") == 90000 + 75000, "DEL 10 the return delivery pays its own INR 750")
	# Empty return.
	var r3 := new_run()
	var v3 := new_truck()
	park_in(r3, v3, "A")
	r3.interact(v3)
	park_in(r3, v3, "B")
	r3.interact(v3)
	r3.cycle_offer()
	check(r3.offer()["id"] == "empty_return", "DEL 11 the second choice at Depot B is the empty return")
	var bal := r3.ledger.balance("driver")
	park_in(r3, v3, "B")
	check(r3.interact(v3) and r3.returning_empty and r3.ledger.balance("driver") == bal, "DEL 12 choosing the empty return pays nothing and starts the drive back")
	park_in(r3, v3, "A")
	check(r3.interact(v3) and not r3.returning_empty and r3.home == "A", "DEL 13 arriving at Depot A ends the empty return and reopens its board")

func test_delivery_owner() -> void:
	var r := new_run("owner")
	var v := new_truck()
	check(r.mode == "owner" and r.contract.mode == "owner", "OWN 01 M switches to owner-driver before loading")
	park_in(r, v, "A")
	r.interact(v)
	var id := r.contract.id
	cross_gate(r, "T1N")
	cross_gate(r, "T2N")
	park_in(r, v, "B")
	r.interact(v)
	var rev := r.ledger.entry_for(id + "/payment")
	check(rev.get("account") == "owner" and int(rev.get("amount_paise", 0)) == 800000, "OWN 02 the owner books the INR 8,000 freight once")
	check(int(r.ledger.entry_for(id + "/reserve").get("amount_paise", 0)) == -36000, "OWN 03 the service reserve for 120 km (INR 360) is booked once")
	check(r.ledger.balance("owner") == 800000 - 40000 - 36000 and r.ledger.balance("driver") == 0, "OWN 04 owner mode: freight minus tolls minus reserve, and nothing goes to a driver wage")
	check(ledger_sum(r) == r.ledger.balance("owner"), "OWN 05 the wallet reconciles with the ledger")

func test_fuel_and_meal() -> void:
	var r := new_run()
	var v := new_truck()
	v.fuel_l = 100.0
	park_in(r, v, "FUEL")
	check(r.interact(v) and near(v.fuel_l, spec.tank_l, 0.01), "FUEL 01 the fuel bay fills the tank (%.1f L)" % v.fuel_l)
	check(r.ledger.balance("employer") == -900000, "FUEL 02 100 L at INR 90 is INR 9,000, paid by the employer")
	check(not r.interact(v) and r.last_result["code"] == "tank_full" and r.ledger.balance("employer") == -900000, "FUEL 03 a full tank is not charged again")
	v.fuel_l = 190.0
	check(r.interact(v) and r.ledger.balance("employer") == -900000 - 90000, "FUEL 04 a later top-up of 10 L is its own receipt")
	check(r.fuel_seq == 2 and r.ledger.count_prefix(r.contract.id + "/fuel/") == 2, "FUEL 05 each fill has its own numbered receipt")
	var m := new_run()
	var vm := new_truck()
	park_in(m, vm, "F1_bay_t1")
	var t0 := m.clock.minutes
	check(m.interact(vm) and m.ledger.balance("driver") == -12000 and near(m.clock.minutes - t0, 20.0, 0.001), "MEAL 01 a meal at the dhaba costs the driver INR 120 and 20 minutes")
	check(not m.interact(vm) and m.last_result["code"] == "meal_done" and m.ledger.balance("driver") == -12000, "MEAL 02 a second meal on the same job is refused, not charged")
	var late := new_run()
	var vl := new_truck()
	park_in(late, vl, "F1_bay_t1")
	late.clock.minutes = 1440.0 + 23.5 * 60.0
	check(not late.interact(vl) and late.last_result["code"] == "closed", "MEAL 03 the dhaba is closed at 23:30")
	var own := new_run("owner")
	var vo := new_truck()
	park_in(own, vo, "F1_bay_t1")
	own.interact(vo)
	check(own.ledger.balance("owner") == -12000 and own.ledger.balance("driver") == 0, "MEAL 04 in owner mode the meal is a business cost")
	var rest := new_run()
	var vr := new_truck()
	vr.parked = true
	var t1 := rest.clock.minutes
	check(rest.rest(vr) and near(rest.clock.minutes - t1, 60.0, 0.001), "REST 01 V rests one hour with the brake on")
	vr.parked = false
	check(not rest.rest(vr), "REST 02 you cannot rest while driving")

func test_clock_and_scale() -> void:
	var r := new_run()
	var v := new_truck()
	v.fuel_l = 160.0
	v.pos = Vector2(5000.0, 5000.0)                       # far from every gate
	var t0 := r.clock.minutes
	var speed := 20.0
	var dist := 0.0
	v.speed = speed
	v.parked = false
	var steps := int(r.route_m / speed / DT)
	for i in steps:
		var prev := v.pos
		v.pos += Vector2(speed * DT, 0.0)
		dist += speed * DT
		r.step(DT, v, prev, v.fuel_l)
	var minutes := r.clock.minutes - t0
	# 120 km at 72 km/h is 100 business minutes.
	check(near(minutes, 100.0, 3.0), "TIME 01 driving the route at 72 km/h takes about 100 business minutes for the 120 km it stands for (%.1f)" % minutes)
	check(near(dist, r.route_m, 1.0), "TIME 02 the real distance driven is the route's %.0f m" % dist)
	# The same time crawled at queue speed runs 1:1.
	var q := new_run()
	var vq := new_truck()
	vq.pos = Vector2(5000.0, 5000.0)
	vq.speed = 1.0
	vq.parked = false
	var tq := q.clock.minutes
	for i in 600:
		var pq := vq.pos
		vq.pos += Vector2(1.0 * DT, 0.0)
		q.step(DT, vq, pq, vq.fuel_l)
	check(near(q.clock.minutes - tq, 10.0 / 60.0, 0.01), "TIME 03 ten real seconds in a queue are ten business seconds (no compression)")
	# Diesel for the represented distance.
	var f := new_run()
	var vf := new_truck()
	vf.pos = Vector2(5000.0, 5000.0)
	vf.fuel_l = 160.0
	vf.speed = 20.0
	vf.parked = false
	for i in 600:
		var pf := vf.pos
		var before := vf.fuel_l
		vf.pos += Vector2(20.0 * DT, 0.0)
		vf.fuel_l -= 0.0004
		f.step(DT, vf, pf, before)
	var burned := 160.0 - vf.fuel_l
	check(burned > 0.0004 * 600.0 * 10.0, "TIME 04 diesel burns in step with the compressed clock, not at the pilot's short-road rate (%.2f L in 10 s)" % burned)

# ---------------------------------------------------------------- saving
func test_save_restore() -> void:
	var r := new_run()
	var v := new_truck()
	park_in(r, v, "A")
	r.interact(v)
	cross_gate(r, "T1N")
	v.fuel_l = 80.0
	var snap_text := JSON.stringify(r.save_dict(v))
	var snap := JSON.parse_string(snap_text) as Dictionary
	var r2 := new_run()
	var v2 := new_truck()
	check(r2.restore(snap, v2), "SAVE 01 a saved loaded-truck run restores (" + r2.restore_error + ")")
	check(r2.ledger.count() == r.ledger.count() and r2.ledger.balance("employer") == r.ledger.balance("employer") and r2.contract.state == "loaded" and r2.contract.id == r.contract.id, "SAVE 02 ledger, contract state and job id come back exactly")
	check(near(r2.clock.minutes, r.clock.minutes, 0.001) and v2.cargo_kg == v.cargo_kg and near(v2.fuel_l, 80.0, 0.001) and v2.pos.distance_to(v.pos) < 0.001, "SAVE 03 clock, cargo, fuel and position come back")
	var c1 := r2.ledger.count()
	r2.restore(snap, v2)
	check(r2.ledger.count() == c1 and r2.ledger.balance("employer") == r.ledger.balance("employer"), "SAVE 04 loading the same save twice adds no money and no expense")
	# Finishing the delivery after a reload pays exactly once.
	park_in(r2, v2, "B")
	r2.interact(v2)
	check(r2.ledger.balance("driver") == 90000 and r2.ledger.count_prefix(r.contract.id + "/payment") == 1, "SAVE 05 delivering after a reload pays exactly once")
	# Tampered saves are refused and change nothing.
	var untouched := r2.ledger.count()
	var fails := 0
	var tampers := {
		"version": func(d: Dictionary) -> void: d["run_v"] = 99,
		"map": func(d: Dictionary) -> void: d["map_id"] = "elsewhere",
		"nan position": func(d: Dictionary) -> void: d["x"] = "far",
		"outside the map": func(d: Dictionary) -> void: d["x"] = 99999.0,
		"negative fuel": func(d: Dictionary) -> void: d["vehicle"]["fuel_l"] = -5.0,
		"fuel over the tank": func(d: Dictionary) -> void: d["vehicle"]["fuel_l"] = 900.0,
		"cargo disagrees": func(d: Dictionary) -> void: d["cargo"]["kg"] = 12345,
		"state without payment": func(d: Dictionary) -> void: d["contract"]["state"] = "settled",
		"mode": func(d: Dictionary) -> void: d["mode"] = "tycoon",
		"depot": func(d: Dictionary) -> void: d["home"] = "Z",
		"job counter": func(d: Dictionary) -> void: d["job_seq"] = 7,
		"fuel counter": func(d: Dictionary) -> void: d["fuel_seq"] = 3,
		"ledger amount": func(d: Dictionary) -> void: d["ledger"]["entries"][0]["amount_paise"] = "lots",
	}
	var fresh_fuel := new_truck().fuel_l
	for name in tampers:
		var bad := JSON.parse_string(snap_text) as Dictionary
		tampers[name].call(bad)
		var probe := new_run()
		var vp := new_truck()
		var ok := probe.restore(bad, vp)
		if ok or probe.ledger.count() != 0 or vp.fuel_l != fresh_fuel:
			fails += 1
			printerr("   tamper not refused: ", name)
	check(fails == 0, "SAVE 06 thirteen kinds of damaged or edited save are refused and leave a fresh run untouched")
	check(r2.ledger.count() == untouched, "SAVE 07 a refused load never touches the run that was playing")
	# Through the real save file: written atomically with a checksum.
	var path := "user://phase3_test_save.json"
	SaveStore.delete_all(path)
	var w1 := SaveStore.write(path, r.save_dict(v))
	var w2 := SaveStore.write(path, r.save_dict(v))
	var back := SaveStore.read(path)
	check(bool(w1.get("ok", false)) and bool(w2.get("ok", false)) and bool(back.get("ok", false)), "SAVE 08 the run is written through the versioned, checksummed save store")
	var r3 := new_run()
	var v3 := new_truck()
	check(back.has("payload") and r3.restore(back["payload"], v3) and r3.contract.id == r.contract.id, "SAVE 09 and reads back into a working run")
	SaveStore.delete_all(path)

# ---------------------------------------------------------------- GPS
func test_gps() -> void:
	var r := new_run()
	var g := Gps.new()
	var start := map.route_via(["n1718821676", "n11885770040"])
	var plan := map.drive_plan(start["steps"])
	var pts: PackedVector3Array = plan["pts"]
	var p0 := Vector2(pts[3].x, pts[3].z)
	var h := Vector2(pts[4].x - pts[3].x, pts[4].z - pts[3].z).normalized()
	var yaw := atan2(-h.x, -h.y)
	var edge: int = map.edge_by_id["w261416224_4"]
	# Before loading the goal is Depot A, on this very road.
	var goal := r.goal()
	var info := g.update(map, p0, yaw, edge, goal)
	check(bool(info["ok"]) and String(info["text"]).contains("DEPOT A") and float(info["dist_m"]) > 50.0, "GPS 01 on Depot A's road the guide reports how far the bay is: " + String(info["text"]))
	var bay_c: Vector2 = (r.sites["A"]["bay"] as Dictionary)["c"]
	var at_bay := g.update(map, bay_c, yaw, edge, goal)
	check(String(at_bay["turn"]) == "arrive", "GPS 02 at the bay the guide says you have arrived: " + String(at_bay["text"]))
	# Loaded: the goal is Depot B, reached by the slip road and the carriageway.
	var v := new_truck()
	park_in(r, v, "A")
	r.interact(v)
	var goal_b := r.goal()
	check(goal_b["name"] == "DEPOT B" and goal_b["node"] == "n2670324872", "GPS 03 after loading the goal is Depot B")
	var before := g.reroutes
	var i1 := g.update(map, bay_c, yaw, edge, goal_b)
	var again := g.update(map, bay_c + h * 3.0, yaw, edge, goal_b)
	check(bool(i1["ok"]) and g.reroutes == before + 1 and float(again["dist_m"]) <= float(i1["dist_m"]), "GPS 04 the route is built once and the distance only shrinks as you drive: " + String(i1["text"]))
	check(float(i1["dist_m"]) > 3000.0 and float(i1["dist_m"]) < 3900.0, "GPS 05 the distance to Depot B from Depot A is about the legal route length (%.0f m)" % float(i1["dist_m"]))
	check(String(i1["turn"]) in ["exit", "left", "right", "straight", "merge"] and String(i1["text"]) != "", "GPS 06 the next manoeuvre is named (" + String(i1["turn"]) + ")")
	var off := g.update(map, bay_c, yaw, -1, goal_b)
	check(not bool(off["ok"]) and String(off["text"]).contains("road"), "GPS 07 off the road the guide says so")
	var nb: int = map.edge_by_id["nb_01"]
	var ep: PackedVector3Array = map.edges[nb]["pts"]
	var q := Vector2(ep[5].x, ep[5].z)
	var dirn := Vector2(ep[6].x - ep[5].x, ep[6].z - ep[5].z).normalized()
	var wrong := g.update(map, q, atan2(dirn.x, dirn.y), nb, goal_b)
	check(not bool(wrong["ok"]) and String(wrong["turn"]) == "wrong_way", "GPS 08 facing against a one-way carriageway is called out")
	var fine := g.update(map, q, atan2(-dirn.x, -dirn.y), nb, goal_b)
	check(bool(fine["ok"]) and float(fine["dist_m"]) > 1000.0, "GPS 09 the right way on the carriageway still gives a route to Depot B (%.0f m)" % float(fine["dist_m"]))
	# The way back: from Depot B to Depot A on local roads.
	var back := new_run()
	back.home = "B"
	back.offer_i = 0
	back._prepare(false)
	check(back.goal()["name"] == "DEPOT B" and back.offer()["id"] == "steel_return", "GPS 10 at Depot B the guide first points at Depot B itself, until the steel is on board")
	var vb := new_truck()
	park_in(back, vb, "B")
	back.interact(vb)
	var ga := back.goal()
	var eb: int = map.edge_by_id["w290366477_13"]
	var bc: Vector2 = (back.sites["B"]["bay"] as Dictionary)["c"]
	var st := Gps.station(map, eb, bc)
	var tt: Vector2 = st["t"]                                 # stored order runs from the dead end to the junction
	var gb := Gps.new()
	var ie := gb.update(map, bc, atan2(-tt.x, -tt.y), eb, ga)
	check(ga["name"] == "DEPOT A" and bool(ie["ok"]) and float(ie["dist_m"]) > 2500.0 and float(ie["dist_m"]) < 4000.0, "GPS 11 loaded at Depot B the guide plans the return to Depot A by local roads (%.0f m)" % float(ie["dist_m"]))

# ---------------------------------------------------------------- day and night
func test_day_night() -> void:
	var doy := 43
	var st := DayNight.sun_times(doy)
	check(float(st[0]) > 6.0 * 60.0 + 20.0 and float(st[0]) < 6.0 * 60.0 + 55.0 and float(st[1]) > 17.0 * 60.0 + 55.0 and float(st[1]) < 18.0 * 60.0 + 25.0, "SUN 01 on 12 February the model's sun rises about %s and sets about %s" % [DayNight.clock_text(float(st[0])), DayNight.clock_text(float(st[1]))])
	var noon := DayNight.elevation_deg(DayNight.NOON_MIN, doy)
	check(noon > 60.0 and noon < 67.0, "SUN 02 midday elevation in February is %.1f degrees at 13.7 N" % noon)
	check(DayNight.elevation_deg(120.0, doy) < -30.0 and DayNight.elevation_deg(DayNight.NOON_MIN, doy + 120) > 75.0, "SUN 03 the sun is far below the horizon at 02:00 and high in early June")
	var a := DayNight.at(DayNight.NOON_MIN, doy)
	var n := DayNight.at(120.0, doy)
	var dusk := DayNight.at(float(st[1]) + 25.0, doy)
	check(float(a["night"]) < 0.01 and float(n["night"]) > 0.99 and not bool(a["lamps"]) and bool(n["lamps"]) and bool(dusk["lamps"]), "SUN 04 lamps stay off at noon and come on at night and by dusk")
	check((a["sky_top"] as Color).get_luminance() > 2.0 * (n["sky_top"] as Color).get_luminance() and float(a["light_energy"]) > 5.0 * float(n["light_energy"]), "SUN 05 the day sky and sun are much brighter than the night's")
	var cloudy := DayNight.at(DayNight.NOON_MIN, doy, 1.0)
	check(float(cloudy["light_energy"]) < float(a["light_energy"]) * 0.6, "SUN 06 cloud dims the sun")
	var jump := 0.0
	var prev: Dictionary = DayNight.at(0.0, doy)
	var dir_jump := 0.0
	for m in range(5, 1440 * 3, 5):
		var cur := DayNight.at(float(m), doy)
		jump = maxf(jump, absf(float(cur["light_energy"]) - float(prev["light_energy"])))
		jump = maxf(jump, absf(float(cur["ambient_energy"]) - float(prev["ambient_energy"])))
		jump = maxf(jump, col_dist(cur["sky_top"], prev["sky_top"]) * 0.5)
		dir_jump = maxf(dir_jump, (cur["light_dir"] as Vector3).angle_to(prev["light_dir"]))
		prev = cur
	check(jump < 0.2, "SUN 07 over three days no lighting value jumps by more than 0.2 in five minutes (largest %.3f)" % jump)
	check(DayNight.day_of_year(0.0, 43) == 43 and DayNight.day_of_year(1440.0 * 5.0, 43) == 48 and DayNight.day_of_year(1440.0 * 330.0, 43) == 8, "SUN 08 the day of the year counts on and wraps at the end of the year")
	check(DayNight.clock_text(1440.0 + 7.0 * 60.0 + 5.0) == "07:05", "SUN 09 clock text")
	check(rad_to_deg(dir_jump) < 40.0, "SUN 10 the light direction never swings more than %.0f degrees in five minutes" % rad_to_deg(dir_jump))

# ---------------------------------------------------------------- weather
func wet_days(seed_in: int, first_doy: int, days: int) -> int:
	var w := Weather.new(seed_in, first_doy)
	var n := 0
	for d in days:
		if w.is_wet_day(d):
			n += 1
	return n

func test_weather() -> void:
	var seeds := 400
	var jul := 0
	var oct := 0
	var jan := 0
	var aug := 0
	for s in seeds:
		jul += wet_days(s + 1, 182, 31)
		oct += wet_days(s + 1, 274, 31)
		jan += wet_days(s + 1, 1, 31)
		aug += wet_days(s + 1, 213, 31)
	var mj := float(jul) / seeds
	var mo := float(oct) / seeds
	var ma := float(aug) / seeds
	var mjan := float(jan) / seeds
	check(near(mj, 8.6, 0.5), "WX 01 July averages %.2f rainy days over %d seeded months (Chitradurga normal 8.6)" % [mj, seeds])
	check(near(mo, 7.6, 0.5) and near(ma, 8.8, 0.5), "WX 02 October averages %.2f (normal 7.6) and August %.2f (normal 8.8)" % [mo, ma])
	check(mjan < 0.6, "WX 03 January is almost always dry (%.2f rainy days, normal 0.2)" % mjan)
	var runs := 0
	var wet_after_wet := 0
	for s in 200:
		var w := Weather.new(s + 1, 182)
		for d in range(1, 31):
			if w.is_wet_day(d - 1):
				runs += 1
				if w.is_wet_day(d):
					wet_after_wet += 1
	check(near(float(wet_after_wet) / maxf(runs, 1), 0.55, 0.06), "WX 04 rainy days come in spells: the chance of rain after a rainy day is %.2f (design value 0.55)" % (float(wet_after_wet) / maxf(runs, 1)))
	# Same seed gives the same weather whatever order it is asked in, and a reload resumes it.
	var w1 := Weather.new(7, 182)
	var w2 := Weather.new(7, 182)
	var t_far := 1440.0 * 20.0 + 15.0 * 60.0
	var far1 := w1.at(t_far)
	var near1 := w1.at(1440.0 * 3.0 + 900.0)
	var near2 := w2.at(1440.0 * 3.0 + 900.0)
	var far2 := w2.at(t_far)
	check(str(far1) == str(far2) and str(near1) == str(near2), "WX 05 the same seed gives the same weather in any order, so a reload resumes the same sky")
	# A shower: find a wet day and look inside it.
	var ws := Weather.new(3, 182)
	var day := 0
	while not ws.is_wet_day(day) and day < 60:
		day += 1
	var sh := ws.shower(day)
	var mid := (float(sh["start"]) + float(sh["end"])) * 0.5
	var in_rain := ws.at(mid)
	var before := ws.at(float(sh["start"]) - 200.0)
	var after := ws.at(float(sh["end"]) + 30.0)
	check(not sh.is_empty() and float(in_rain["rain"]) > 0.3 and float(in_rain["rain"]) <= 1.0, "WX 06 inside a shower it rains (%.2f)" % float(in_rain["rain"]))
	check(float(in_rain["cloud"]) > float(before["cloud"]) and float(in_rain["wetness"]) > 0.9, "WX 07 clouds build before and the road is wet in the rain")
	check(float(before["wetness"]) == 0.0 and float(after["wetness"]) < float(in_rain["wetness"]) and float(after["wetness"]) > 0.0, "WX 08 the road is dry before the rain and still drying 30 minutes after it (%.2f)" % float(after["wetness"]))
	check(float(in_rain["visibility_m"]) < float(before["visibility_m"]) and float(in_rain["visibility_m"]) >= Weather.VIS_RAIN_M - 0.01, "WX 09 rain cuts visibility (%.0f m against %.0f m)" % [float(in_rain["visibility_m"]), float(before["visibility_m"])])
	check(float(in_rain["temp_c"]) > 10.0 and float(in_rain["temp_c"]) < 45.0 and float(before["temp_c"]) > 10.0 and float(before["temp_c"]) < 45.0, "WX 10 temperatures stay plausible")
	check(near(Weather.grip(0.8, 0.5, 0.0), 0.8, 0.001) and near(Weather.grip(0.8, 0.5, 1.0), 0.5, 0.001) and near(Weather.grip(0.8, 0.5, 0.5), 0.65, 0.001), "WX 11 grip blends between dry and wet")
	# The practice shower (F4).
	var wf := Weather.new(1, 43)
	var calm := wf.at(1015.0)
	wf.force_shower(1000.0, 50.0, 0.8)
	var forced := wf.at(1015.0)
	check(float(calm["rain"]) == 0.0 and float(forced["rain"]) > 0.5 and float(forced["wetness"]) > 0.9 and float(forced["temp_c"]) < float(calm["temp_c"]), "WX 12 a practice shower makes it rain on a dry day and cools it")
	# Wet road grip really lengthens braking: the same truck on dry and on fully wet ground.
	var stop_dry := brake_distance(1.0)
	var stop_wet := brake_distance(0.0)
	check(stop_wet > stop_dry * 1.15, "WX 13 braking from 60 km/h takes %.1f m on a wet road against %.1f m on a dry one" % [stop_wet, stop_dry])

func brake_distance(mu_scale: float) -> float:
	var v := Vehicle.new(spec)
	v.cargo_kg = 6000
	v.mu = lerpf(spec.mu_wet, spec.mu_dry, mu_scale)
	v.parked = false
	v.speed = 60.0 / 3.6
	v.match_gear()
	var d := 0.0
	var t := 0.0
	while v.speed > 0.05 and t < 30.0:
		var p := v.pos
		v.step(DT, 0.0, 1.0, 0.0)
		d += v.pos.distance_to(p)
		t += DT
	return d

# ---------------------------------------------------------------- traffic
func new_traffic(density: String, seed_in := 11) -> Traffic:
	var t := Traffic.new()
	if not t.setup(map, seed_in, density):
		printerr("traffic setup: ", t.error)
	return t

func far_player() -> Dictionary:
	return {"pos": Vector2(1.0e6, 1.0e6), "yaw": 0.0, "speed": 0.0, "hw": 1.25, "hl": 4.5}

func overlaps(t: Traffic) -> int:
	var n := 0
	for i in t.vehicles.size():
		var a: Dictionary = t.vehicles[i]
		if not bool(a["alive"]):
			continue
		for j in range(i + 1, t.vehicles.size()):
			var b: Dictionary = t.vehicles[j]
			if not bool(b["alive"]) or int(a["chain"]) != int(b["chain"]):
				continue
			if absf(float(a["lat"]) - float(b["lat"])) < (float(a["wid"]) + float(b["wid"])) * 0.5 - 0.05 and absf(float(a["s"]) - float(b["s"])) < (float(a["len"]) + float(b["len"])) * 0.5 - 0.05:
				n += 1
	return n

func plant(t: Traffic, chain: int, kind: String, s: float, lane: int, v: float, vdes: float) -> Dictionary:
	var kd: Dictionary = t.kinds[kind]
	var veh := {"id": t._next_id, "box": "ai_%d" % t._next_id, "kind": kind, "chain": chain, "lane": lane, "lat": float(t.lane_lat[lane]),
		"lat_to": float(t.lane_lat[lane]), "s": s, "v": v, "vdes": vdes, "len": float(kd["len"]), "wid": float(kd["wid"]), "seg": 0,
		"hold": 0.0, "variant": 0, "alive": true, "lc_t": 99.0, "wait": 0.0}
	t._next_id += 1
	t.vehicles.append(veh)
	t._by_box[veh["box"]] = veh
	return veh

func gap_between(rear: Dictionary, front: Dictionary) -> float:
	return float(front["s"]) - float(rear["s"]) - (float(front["len"]) + float(rear["len"])) * 0.5

func test_traffic() -> void:
	var counts := {}
	for d in ["off", "low", "medium", "high"]:
		counts[d] = new_traffic(d).count_alive()
	check(counts["off"] == 0 and counts["low"] > 0 and counts["low"] < counts["medium"] and counts["medium"] < counts["high"], "TRF 01 density presets give more vehicles each step %s" % str(counts))
	var t := new_traffic("high")
	var kinds_seen := {}
	for v: Dictionary in t.vehicles:
		kinds_seen[v["kind"]] = true
	check(kinds_seen.size() >= 6, "TRF 02 the mix includes cars, bikes, autos, buses, trucks and tractors (%d kinds present)" % kinds_seen.size())
	var worst := 0
	var wrong_speed := 0
	var took := PackedFloat64Array()                         # ms per simulated second, the traffic code alone
	for sec in 240:
		var t0 := Time.get_ticks_usec()
		for i in 60:
			t.step(DT, far_player())
		took.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		worst += overlaps(t)
		for v: Dictionary in t.vehicles:
			if bool(v["alive"]) and (float(v["v"]) < -0.001 or float(v["v"]) > float(v["vdes"]) * 1.02 + 0.1):
				wrong_speed += 1
	took.sort()                                              # the median second: other programs on the computer disturb an average
	check(worst == 0, "TRF 03 in four simulated minutes of dense traffic no two vehicles ever overlap")
	check(wrong_speed == 0, "TRF 04 nobody reverses or exceeds the speed they wanted")
	check(int(t.stats["lane_changes"]) >= 1 and int(t.stats["respawns"]) >= 1, "TRF 05 faster vehicles overtake and vehicles that leave the pilot return at its start (%d lane changes, %d respawns)" % [int(t.stats["lane_changes"]), int(t.stats["respawns"])])
	var per_tick := took[120] * 240.0 / float(maxi(int(t.stats["ticks"]), 1))
	check(per_tick < 3.0, "TRF 06 one 30 Hz traffic tick costs %.2f ms (median) with %d vehicles (worst %.2f ms)" % [per_tick, t.count_alive(), float(t.stats["max_ms"])])
	# Car following: a faster vehicle that cannot change lane queues behind a slow one.
	var f := new_traffic("off")
	var lead := plant(f, 0, "tractor", 300.0, 0, 5.0, 5.0)
	var tail := plant(f, 0, "auto", 200.0, 0, 12.0, 12.0)
	var min_gap := INF
	for i in 60 * 80:
		f.step(DT, far_player())
		min_gap = minf(min_gap, gap_between(tail, lead))
	check(min_gap > 0.5 and float(tail["v"]) < 5.6 and float(tail["v"]) > 3.5, "TRF 07 a faster vehicle slows to the leader's speed and keeps a gap (smallest %.1f m, %.1f m/s)" % [min_gap, float(tail["v"])])
	# Overtaking: a truck allowed to use the next lane goes round the tractor.
	var o := new_traffic("off")
	var slow := plant(o, 0, "tractor", 300.0, 0, 5.0, 5.0)
	var fast := plant(o, 0, "truck", 200.0, 0, 13.0, 14.0)
	fast["lc_t"] = 0.1
	var passed := false
	var hit := false
	for i in 60 * 70:
		o.step(DT, far_player())
		if overlaps(o) > 0:
			hit = true
		if float(fast["s"]) > float(slow["s"]) + 12.0:
			passed = true
	check(passed and not hit and int(o.stats["lane_changes"]) >= 1, "TRF 08 a truck behind a tractor moves out, passes it without touching it and carries on")
	# The player is traffic too: a stopped truck in the lane stops what comes up behind it.
	var p := new_traffic("off")
	var cp := p._chain_point(p.chains[0], 400.0, float(p.lane_lat[0]))
	var tg: Vector2 = cp["t"]
	var pl := {"pos": Vector2((cp["p"] as Vector3).x, (cp["p"] as Vector3).z), "yaw": atan2(-tg.x, -tg.y), "speed": 0.0, "hw": 1.25, "hl": 4.5}
	var chaser := plant(p, 0, "auto", 300.0, 0, 12.0, 12.0)
	var closest := INF
	for i in 60 * 60:
		p.step(DT, pl)
		closest = minf(closest, (400.0 - float(chaser["s"])) - (4.5 + float(chaser["len"]) * 0.5))
	check(closest > 0.3 and float(chaser["v"]) < 0.5, "TRF 09 traffic stops behind a parked truck instead of driving through it (%.1f m left, %.2f m/s)" % [closest, float(chaser["v"])])
	# Collision boxes: only vehicles near the player have one, and they follow the vehicle.
	var world := Collision.new()
	var c := new_traffic("medium", 5)
	c.attach_world(world)
	var v0: Dictionary = c.vehicles[0]
	var ps := c.pose(v0)
	var pp := Vector2((ps["p"] as Vector3).x, (ps["p"] as Vector3).z)
	var plr := {"pos": pp + Vector2(0.0, 30.0), "yaw": 0.0, "speed": 0.0, "hw": 1.25, "hl": 4.5}
	for i in 120:
		c.step(DT, plr)
	var vp := c.pose(v0)
	var box: Dictionary = world._index.get(String(v0["box"]), {})
	var vp3: Vector3 = vp["p"]
	check(not box.is_empty() and Vector2(float(box["cx"]), float(box["cz"])).distance_to(Vector2(vp3.x, vp3.z)) < 2.5, "TRF 10 a nearby vehicle has a collision box that follows it")
	var hit_q := world.query(Vector2(float(box["cx"]), float(box["cz"])), 0.0, 1.0, 1.0, vp3.y)
	check(not hit_q.is_empty() and String(hit_q["id"]).begins_with("ai_"), "TRF 11 the truck's contact test sees it (%s)" % String(hit_q.get("id", "-")))
	c.player_hit(String(v0["box"]))
	for i in 60:
		c.step(DT, plr)
	check(float(v0["v"]) == 0.0 and int(c.stats["hits"]) == 1, "TRF 12 a vehicle you hit stops for a few seconds")
	var n_boxes := world.boxes.size()
	c.set_density("off")
	check(c.count_alive() == 0 and world.boxes.size() < n_boxes, "TRF 13 switching traffic off removes the vehicles and their boxes")
	c.set_density("low")
	check(c.count_alive() > 0, "TRF 14 switching it back on refills the road")

# ---------------------------------------------------------------- controls
func test_controls() -> void:
	Controls.install()
	var ok := true
	for a in ["next_order", "owner_mode", "rest", "traffic"]:
		if not InputMap.has_action(a) or a not in Controls.PRESS_ACTIONS:
			ok = false
	check(ok, "KEY 01 J, M, V and Y are registered as one-shot actions")
	var seen := {}
	var dup := ""
	for a in Controls.TABLE:
		for k in Controls.TABLE[a].get("keys", []):
			if seen.has(k):
				dup = "%s and %s" % [seen[k], a]
			seen[k] = a
	check(dup == "", "KEY 02 no key is bound to two actions " + dup)

# ---------------------------------------------------------------- a full delivery driven on the road
func slice_plan(plan: Dictionary, s0: float, s1: float) -> Dictionary:
	var src: PackedVector3Array = plan["pts"]
	var pts := PackedVector3Array()
	var kmh := PackedFloat32Array()
	var edge := PackedInt32Array()
	var fwd := PackedByteArray()
	var acc := 0.0
	for i in src.size():
		if i > 0:
			acc += Vector2(src[i].x - src[i - 1].x, src[i].z - src[i - 1].z).length()
		if acc >= s0 and acc <= s1:
			pts.append(src[i])
			kmh.append(plan["kmh"][i])
			edge.append(plan["edge"][i])
			fwd.append(plan["fwd"][i])
	return {"pts": pts, "kmh": kmh, "edge": edge, "fwd": fwd}

func plan_len(plan: Dictionary) -> float:
	var src: PackedVector3Array = plan["pts"]
	var acc := 0.0
	for i in range(1, src.size()):
		acc += Vector2(src[i].x - src[i - 1].x, src[i].z - src[i - 1].z).length()
	return acc

func drive(r: RoadRun, v: Vehicle, plan: Dictionary) -> Dictionary:
	var ap := Autodrive.new()
	ap.start(v, plan, true)
	var t := 0.0
	var impacts := 0
	while not ap.done and t < 900.0:
		var c := ap.command()
		var prev := v.pos
		var fuel_before := v.fuel_l
		v.step(DT, c["throttle"], c["brake"], c["steer"])
		RoadGround.apply(map, v, false, 22.0, 0.0)
		r.step(DT, v, prev, fuel_before)
		for e in v.drain_events():
			if e["kind"] == "impact":
				impacts += 1
		t += DT
	return {"done": ap.done, "t": t, "impacts": impacts, "cross": ap.max_cross}

func test_full_drive() -> void:
	var r := new_run()
	var v := new_truck()
	v.world = Collision.new()
	v.fuel_l = 160.0
	var all := map.route(String(r.cfg["route"]["from"]), String(r.cfg["route"]["to"]))
	var plan := map.drive_plan(all["steps"])
	var total := plan_len(plan)
	var pts: PackedVector3Array = plan["pts"]
	var h := Vector2(pts[1].x - pts[0].x, pts[1].z - pts[0].z).normalized()
	var a_station := float((r.sites["A"] as Dictionary)["station_m"])
	RoadGround.place(map, v, pts[0], h)
	# Phase 1: the first few metres to Depot A's bay.
	var d1 := drive(r, v, slice_plan(plan, 0.0, a_station - 2.0))
	v.speed = 0.0
	v.parked = true
	r.park_timer = 9.0
	var site := r.site_at(v)
	check(bool(d1["done"]) and not site.is_empty() and String(site["id"]) == "A", "DRIVE 01 the truck drives the road to Depot A's bay and stops inside it (site %s)" % String(site.get("id", "none")))
	if site.is_empty() or String(site["id"]) != "A":
		park_in(r, v, "A")
	check(r.interact(v), "DRIVE 02 Enter loads: " + String(r.last_result["text"]))
	var t_load := r.clock.minutes
	v.parked = false
	# Phase 2: the haul to Depot B.
	var b_station := float((r.sites["B"] as Dictionary)["station_m"])
	var d2 := drive(r, v, slice_plan(plan, a_station - 2.0, total - b_station))
	var id := r.contract.id
	check(bool(d2["done"]) and int(d2["impacts"]) == 0, "DRIVE 03 the loaded truck reaches Depot B with no impacts (%.0f s of driving)" % float(d2["t"]))
	check(r.ledger.count_prefix(id + "/L1/T1N") == 1 and r.ledger.count_prefix(id + "/L1/T2N") == 1 and r.ledger.balance("employer") == -40000, "DRIVE 04 the two tolls on the carriageway were each charged once (%s)" % money_text(-r.ledger.balance("employer")))
	var took := r.clock.minutes - t_load
	check(took > 50.0 and took < 200.0, "DRIVE 05 the haul took %.0f business minutes for the 120 km it stands for" % took)
	var burned := 160.0 - v.fuel_l
	check(burned > 10.0 and burned < 80.0, "DRIVE 06 the trip burned %.1f L of diesel (the design fixture assumes about 30 L for 120 km)" % burned)
	v.speed = 0.0
	v.parked = true
	r.park_timer = 9.0
	var at_b := r.site_at(v)
	check(not at_b.is_empty() and String(at_b["id"]) == "B", "DRIVE 07 the truck came to rest inside Depot B's bay (site %s)" % String(at_b.get("id", "none")))
	if at_b.is_empty():
		park_in(r, v, "B")
	check(r.interact(v) and r.ledger.balance("driver") >= 81000, "DRIVE 08 Enter at Depot B delivers and pays the driver (%s)" % money_text(r.ledger.balance("driver")))
	check(ledger_sum(r) == r.ledger.balance("driver") + r.ledger.balance("employer"), "DRIVE 09 the books balance after the whole delivery")

# ---------------------------------------------------------------- the road scene (the real scene, stepped by hand)
func key(r, code: int) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = code
	r._unhandled_key_input(e)

func scene_run(r, seconds: float) -> void:
	for i in int(seconds / DT):
		r._physics_process(DT)

# Puts the scene's truck at rest, parked and dwell-served, inside a site's bay.
func scene_park(r, site_id: String) -> void:
	var b: Dictionary = r.job.sites[site_id]["bay"]
	var f: Vector2 = b["f"]
	r.veh.pos = b["c"]
	r.veh.yaw = atan2(-f.x, -f.y)
	r.veh.speed = 0.0
	r.veh.parked = true
	r.job.park_timer = 9.0
	r.apply_ground()

func test_scene() -> void:
	Controls.install()
	var r = load("res://road.tscn").instantiate()
	r.map_dir = "res://map/nh48_sira/"          # the 3.65 km pilot: these checks and views know its places
	r.save_path = "user://test_scene_save.json"           # never touch a player's real save
	r.auto_path = "user://test_scene_auto.json"
	root.add_child(r)
	r.set_physics_process(false)
	r.set_process(false)
	await process_frame
	check(r.job != null and r.job_error == "", "SCN 01 the scene sets up the delivery module (%s)" % r.job_error)
	var bay: Dictionary = r.job.sites["A"]["bay"]
	var to_bay: Vector2 = bay["c"] - r.veh.pos
	check(to_bay.length() > 60.0 and to_bay.length() < 160.0 and r.veh.forward_vec(r.veh.yaw).dot(to_bay.normalized()) > 0.9, "SCN 02 the game opens on Depot A's road facing its bay (%.0f m ahead)" % to_bay.length())
	var site_boxes := 0
	for b in r.world.boxes:
		if String(b["id"]).begins_with("site_"):
			site_boxes += 1
	check(site_boxes >= 3, "SCN 03 the loaded cells include solid depot, fuel and gantry bodies (%d boxes)" % site_boxes)
	r.refresh(0.0)
	check(not r.gps_card.visible and r.cab3d["root"].visible and String((r.cab3d["gps"] as Object).info.get("text", "")) == String(r.gps_info.get("text", "-")) and bool(r.gps_info.get("ok", false)), "SCN 04 the GPS unit on the dashboard shows a route to Depot A (%s)" % String(r.gps_info.get("text", "")))
	check(r.credit_label.visible and not r.hud.visible, "SCN 05 the clean screen keeps the map credit but hides the info panels")
	key(r, KEY_H)
	check(r.hud.visible, "SCN 06 H shows the info panels")
	key(r, KEY_H)
	# the order: the empty body, then Enter in the bay loads it
	scene_park(r, "A")
	scene_run(r, 0.1)
	key(r, KEY_ENTER)
	check(r.veh.cargo_kg == 8000 and r.art.freight.visible and r.job.contract.state != "offered", "SCN 07 Enter in Depot A's bay loads the order (%d kg)" % r.veh.cargo_kg)
	var wallet0: int = r.job.wallet_paise()
	key(r, KEY_ENTER)
	check(r.veh.cargo_kg == 8000 and r.job.wallet_paise() == wallet0, "SCN 08 a second Enter does not load or pay twice")
	# J and E only change the order while it is still on the board
	var m0: String = r.job.mode
	key(r, KEY_E)
	check(r.job.mode == m0 and String(r.job.last_result["code"]) == "busy", "SCN 09 E is refused while a load is on board (%s)" % String(r.job.last_result["text"]))
	# T (practice load) must not disturb a real order
	var kg0: int = r.veh.cargo_kg
	key(r, KEY_T)
	check(r.veh.cargo_kg == kg0, "SCN 10 T cannot unload a real order")
	# K saves, a change is made, L brings the saved run back exactly
	var fuel0: float = r.veh.fuel_l
	var pos0: Vector2 = r.veh.pos
	key(r, KEY_K)
	check(FileAccess.file_exists("user://test_scene_save.json"), "SCN 11 K writes the save file")
	r.veh.pos += Vector2(40.0, -30.0)
	r.veh.fuel_l = fuel0 - 20.0
	r.veh.cargo_kg = 0
	key(r, KEY_L)
	check(r.veh.pos.distance_to(pos0) < 0.01 and absf(r.veh.fuel_l - fuel0) < 0.01 and r.veh.cargo_kg == kg0 and r.art.freight.visible, "SCN 12 L restores the truck, the fuel and the load exactly")
	check(r.stream.ready_within(r.veh.pos, 1), "SCN 13 the road cells are loaded around the restored truck")
	# a damaged save is refused and the running game is left alone
	var f := FileAccess.open("user://test_scene_save.json", FileAccess.WRITE)
	f.store_string("{ this is not a save")
	f.close()
	var f2 := FileAccess.open("user://test_scene_save.json.bak", FileAccess.WRITE)
	f2.store_string("also broken")
	f2.close()
	var pos1: Vector2 = r.veh.pos
	key(r, KEY_L)
	check(r.veh.pos == pos1 and r.veh.cargo_kg == kg0, "SCN 14 a broken save is refused and nothing in the running game changes")
	# traffic: Y cycles the density, medium puts vehicles on the road and they are drawn
	var d0: String = r.traffic.density_name
	key(r, KEY_Y)
	check(r.traffic.density_name != d0, "SCN 15 Y changes the traffic density (%s to %s)" % [d0, r.traffic.density_name])
	r.traffic.set_density("medium")
	r.place_on(["nb_in", "nb_out"], 600.0, 12.0)
	r.stream.load_now(r.veh.pos, 2)
	scene_run(r, 6.0)
	r.tview.update(r.veh.pos)
	check(r.traffic.count_alive() > 10 and r.tview.drawn > 0, "SCN 16 traffic is alive (%d) and drawn (%d) around the truck" % [r.traffic.count_alive(), r.tview.drawn])
	var inside := 0
	for v in r.traffic.near(r.veh.pos, 400.0):
		var pz: Vector3 = r.traffic.pose(v)["p"]
		if r.map.surface(pz.x, pz.z, pz.y, -1)["road"]:
			inside += 1
	check(inside >= 5, "SCN 17 the vehicles near the truck are on road surface (%d of the nearby ones)" % inside)
	# the sky: day is bright with no lamps, night turns the headlights on, rain shows the rain
	r.job.clock.minutes = 10.5 * 60.0
	r.wx_minutes = -1.0e9
	r.weather.clear_forced()
	scene_run(r, 0.1)
	r.refresh(0.0)
	var day_energy: float = r.sun.light_energy
	check(not r.rig.lamps_on and not r.rig.spots[0].visible and day_energy > 0.6, "SCN 18 at half past ten the headlights are off and the sun is up (sun %.2f)" % day_energy)
	r.job.clock.minutes = 20.5 * 60.0
	r.wx_minutes = -1.0e9
	scene_run(r, 0.1)
	r.refresh(0.0)
	check(r.rig.lamps_on and r.rig.spots[0].visible and r.sun.light_energy < day_energy * 0.5, "SCN 19 at night the headlights are on and the sun is mostly out (sun %.2f)" % r.sun.light_energy)
	r.job.clock.minutes = 13.0 * 60.0
	key(r, KEY_F4)
	scene_run(r, 8.0)                                     # the shower builds up over a few game minutes
	r.refresh(0.0)
	check(r.wet and r.rig.rain.emitting and float(r.wx["rain"]) > 0.05, "SCN 20 F4 starts a shower: rain falls (%.2f) and the road gets wet (wetness %.2f)" % [float(r.wx["rain"]), float(r.wx["wetness"])])
	key(r, KEY_F4)
	check(not r.wet, "SCN 21 F4 again ends it")
	# the 35 s test: fixed dry day, traffic off, and the player's traffic setting comes back afterwards
	r.traffic.set_density("medium")
	r.start_bench("junction")
	check(r.running and r.traffic.density_name == "off", "SCN 22 the 35 s test starts with traffic off for a repeatable result")
	r.stop_bench("test over")
	check(not r.running and r.traffic.density_name == "medium", "SCN 23 afterwards the traffic setting comes back")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_scene_save.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_scene_save.json.bak"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_scene_auto.json"))
	r.queue_free()
	await process_frame
