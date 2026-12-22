extends SceneTree
# Phase 1 checks. Run: godot --headless --path . --script res://tests_phase1.gd
# Every test drives the real rule code with fixed inputs at the fixed 60 Hz step. Nothing here
# measures graphics speed; see tools/bench_runner.gd for that.
const Drive = preload("res://drive.gd")
const Spec = preload("res://core/vehicle_spec.gd")
const Vehicle = preload("res://core/vehicle.gd")
const Axle = preload("res://core/axle.gd")
const Ledger = preload("res://core/ledger.gd")
const Money = preload("res://core/money.gd")
const Contract = preload("res://core/contract.gd")
const Toll = preload("res://core/toll.gd")
const Clock = preload("res://core/business_clock.gd")
const Collision = preload("res://core/collision.gd")
const SaveStore = preload("res://core/save_store.gd")
const Controls = preload("res://core/controls.gd")
const Economy = preload("res://core/economy.gd")
const Data = preload("res://core/data.gd")
const DT := 1.0 / 60.0
const SAVE_PATH := "user://test_phase1.json"
const YARD_SAVE := "user://test_yard.json"

var failures := 0
var checks := 0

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

func vehicle(cargo := 0, limit := 30.0, wet := false, grade := 0.0) -> Vehicle:
	var v := Vehicle.new(Spec.load_default())
	v.parked = false
	v.cargo_kg = cargo
	v.speed_limit = limit
	v.set_surface(wet)
	v.grade = grade
	return v

func full_throttle(v: Vehicle, secs: float) -> void:
	for i in roundi(secs * 60.0):
		v.step(DT, 1.0, 0.0, 0.0)

func stop_run(cargo: int, v0: float, wet: bool) -> Dictionary:
	var v := vehicle(cargo, 40.0, wet)
	v.speed = v0
	v.match_gear()
	var start := v.pos
	var t := 0.0
	var max_dec := 0.0
	var min_speed := v0
	while v.speed > 0.0 and t < 20.0:
		var before := v.speed
		v.step(DT, 0.0, 1.0, 0.0)
		max_dec = maxf(max_dec, (before - v.speed) / DT)
		min_speed = minf(min_speed, v.speed)
		t += DT
	return {"d": start.distance_to(v.pos), "t": t, "max_dec": max_dec, "min_speed": min_speed, "final": v.speed}

# Closed-form estimate: brake force ramps up linearly, then constant deceleration, ignoring drag.
func stop_estimate(spec, cargo: int, v0: float, mu: float) -> float:
	var m := float(spec.tare_kg + cargo)
	var m_eq: float = m + spec.rot_mass + spec.engine_inertia * pow(spec.final_drive * 1.0, 2.0) / (spec.tyre_r * spec.tyre_r)
	var a: float = minf(spec.brake_force_max, spec.brake_eff * mu * m * 9.81) / m_eq
	var t: float = spec.brake_ramp_up
	var d_ramp := v0 * t - a * t * t / 6.0
	var v1 := v0 - a * t / 2.0
	return d_ramp + v1 * v1 / (2.0 * a)

func fresh_drive(job_seq := 1, mode := "") -> Drive:
	return Drive.new(job_seq, mode)

func place(d: Drive, p: Vector2, yaw := 0.0) -> void:
	d.veh.pos = p
	d.veh.yaw = yaw
	d.veh.speed = 0.0
	d.veh.parked = true
	d.park_timer = 99.0

func deliver_all(d: Drive) -> void:
	d.interact()
	place(d, Drive.DELIVERY)
	d.interact()

func run() -> void:
	test_data()
	test_axle()
	test_dynamics()
	test_steering()
	test_collision()
	test_money_and_ledger()
	test_delivery_payment()
	test_tolls()
	test_save_integrity()
	test_clock()
	test_economy_fixture()
	test_controls()
	await test_yard()
	SaveStore.delete_all(SAVE_PATH)
	SaveStore.delete_all(YARD_SAVE)
	print(checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)

# ---------------------------------------------------------------- the yard scene (input, cab, cones, saves)
func key(y, code: int) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = code
	y._unhandled_key_input(e)

func test_yard() -> void:
	var y = load("res://yard.tscn").instantiate()
	root.add_child(y)
	await process_frame
	check(y.drive.veh.world == y.art.world and y.art.world.boxes.size() > 12 and y.art.cones.size() == 8, "the yard connects the run to its collision world")
	var lane_clear := true
	for z in range(-118, 119):
		lane_clear = lane_clear and y.art.world.query(Vector2(-3.5, z), 0.0, 1.25, 4.5).is_empty()
	check(lane_clear, "the benchmark lane (x = -3.5) has no obstacle along the whole yard")
	# load position keys and axle validation through the real key path
	for i in 4:
		key(y, KEY_PERIOD)
	check(y.drive.contract.cargo_pos_mm == 4500, "the period key moves the load back")
	key(y, KEY_ENTER)
	check(y.drive.job == 0 and y.drive.last_result["code"] == "axle_overload", "Enter refuses an overloaded axle in the yard")
	for i in 4:
		key(y, KEY_COMMA)
	key(y, KEY_ENTER)
	check(y.drive.job == 1 and y.drive.veh.cargo_kg == 8000, "after moving the load forward, Enter loads")
	key(y, KEY_PERIOD)
	check(y.drive.contract.cargo_pos_mm == 3500, "the load cannot be moved once it is on the truck")
	# cones: a knocked cone leaves the world, is drawn lying down, survives save and load, and Tab resets it
	var d = y.drive
	d.veh.parked = false
	d.veh.pos = Vector2(7.0, 76.0)
	d.veh.yaw = 0.0
	d.veh.speed = 6.0
	d.veh.match_gear()
	for i in 300:
		d.step(DT, 0.3, 0.0, 0.0)
		if d.veh.pos.y < 62.0:
			break
	y.art.sync_cones(d.knocked)
	check(d.knocked.has("cone_00") and not y.art.world.has_box("cone_00") and y.art.cone_down[0] and not y.art.cone_down[7], "driving into a cone knocks it over and draws it lying down")
	d.veh.speed = 0.0
	d.veh.parked = true
	y.save_slot(YARD_SAVE, "Test")
	check(FileAccess.file_exists(YARD_SAVE) and "saved" in y.note, "the save key path writes a versioned file")
	y.save_slot(YARD_SAVE, "Test")
	check(FileAccess.file_exists(YARD_SAVE + ".bak"), "a second save keeps the previous one as a backup copy")
	y.act("reset")
	check(y.art.world.has_box("cone_00") and y.drive.knocked.is_empty() and y.drive.job == 0 and not y.art.cone_down[0], "Tab puts the cones back and starts a new run")
	y.load_slot(YARD_SAVE, "Test")
	check(y.drive.job == 1 and y.drive.knocked.has("cone_00") and not y.art.world.has_box("cone_00") and y.art.cone_down[0] and y.drive.veh.world == y.art.world, "loading restores the run, the knocked cone and the collision world")
	var f := FileAccess.open(YARD_SAVE, FileAccess.WRITE)
	f.store_string("garbage")
	f.close()
	y.load_slot(YARD_SAVE, "Test")
	check(y.drive.job == 1 and y.drive.knocked.has("cone_00") and "backup" in y.note, "a damaged save file is recovered from the backup copy, and the run is unharmed")
	# cab and rear view
	y.view = 0
	key(y, KEY_C)
	y.refresh(0.01)
	check(y.view == 1 and y.dashboard.visible and (y.cam.cull_mask & 2) == 0 and y.truck.visible and y.cab_dash.st.has("kmh") and not y.bottom_nodes[0].visible, "the cab view shows the right-hand-drive cab and hides the bottom panel")
	var eye: Vector3 = y.cam.position - y.truck.position
	check(eye.x > 0.3 or absf(y.drive.yaw) > 0.1, "the cab camera sits on the right-hand side of the cab")
	Input.action_press("rear_view")
	await process_frame
	check(y.rear and y.rear_frame.visible and (y.cam.cull_mask & 2) == 0 and not y.dashboard.visible, "holding Z shows the rear view")
	var back: Vector3 = y.cam.position - y.truck.position
	check(back.z > 3.0, "the rear camera is behind the truck")
	Input.action_release("rear_view")
	await process_frame
	check(not y.rear and not y.rear_frame.visible and y.dashboard.visible, "releasing Z returns to the cab")
	key(y, KEY_C)
	key(y, KEY_C)
	y.refresh(0.01)
	check(y.view == 0 and y.truck.visible and y.bottom_nodes[0].visible, "the camera cycle returns to the external view")
	# visual steering: a right turn turns the front wheels clockwise seen from above
	y.drive.veh.wheel = 0.3
	y.refresh(0.01)
	var fronts_right := true
	var rears_straight := true
	for tire in y.art.wheels:
		if tire.position.z < 0:
			fronts_right = fronts_right and tire.rotation.y < -0.1
		else:
			rears_straight = rears_straight and absf(tire.rotation.y) < 0.0001
	check(fronts_right and rears_straight, "front wheels turn to the right for positive steering; rear wheels stay straight")
	y.drive.veh.wheel = 0.0
	# wet road and the performance monitor
	y.act("wet")
	check(y.wet and y.drive.veh.mu == y.drive.spec.mu_wet, "F4 switches the road to wet grip")
	y.act("reset")
	check(y.drive.veh.mu == y.drive.spec.mu_wet, "a reset run keeps the road condition")
	y.act("wet")
	y.act("perf")
	await process_frame
	await process_frame
	y.update_perf_panel()
	check(y.perf_on and y.perf_panel.visible and y.perf_label.text.begins_with("Last ") and "p95" in y.perf_label.text, "F3 shows frame-time statistics")
	y.act("perf")
	check(not y.perf_panel.visible, "F3 hides them again")
	# the benchmark still freezes the truck and body motion
	y.drive.veh.pitch = 0.05
	y.start_test()
	y.record_frame(y.start_us + 1000000)
	y.refresh(0.016)
	check(y.running and y.art.body.rotation == Vector3.ZERO and y.truck.position.x == -3.5, "during the benchmark the truck drives the fixed lane with no body motion")
	key(y, KEY_ESCAPE)
	y.queue_free()
	await process_frame

# ---------------------------------------------------------------- data and axle
func test_data() -> void:
	var s = Spec.load_default()
	check(s.errors.is_empty() and s.tare_kg == 7500 and s.gvw_cap_kg == 18500 and s.rear_cap_kg == 11000, "truck preset loads and validates")
	var bad: Dictionary = Data.trucks()["data"]["trucks"]["rigid_4x2_unbranded"].duplicate(true)
	bad["axle_empty_kg"]["front"] = 3000
	var s2 = Spec.new()
	s2.build("bad", bad)
	check(not s2.errors.is_empty(), "preset with inconsistent axle weights is rejected")
	check(Data.economy()["ok"] and Data.yard()["ok"] and Drive.new().data_errors.is_empty(), "economy and yard data load without errors")

func test_axle() -> void:
	var s = Spec.load_default()
	var a := Axle.check(s, 8000, 3500)
	check(a["front"] == 5800 and a["rear"] == 9700 and a["gross"] == 15500 and a["ok_load"], "TRK01 8 t at 3.5 m: front 5,800 rear 9,700 passes")
	var b := Axle.check(s, 8000, 4500)
	check(b["front"] == 4200 and b["rear"] == 11300 and not b["ok_load"] and String(b["problems"][0]).begins_with("Rear axle overload"), "TRK01 8 t at 4.5 m: rear 11,300 fails the 11,000 cap")
	check(not Axle.check(s, 12000, 2500)["ok_load"], "12 t at 2.5 m fails (front axle)")
	check(not Axle.check(s, 11200, 2500)["ok_load"], "heavy cargo fails")
	check(not Axle.loads(3400, 4100, 100, 5001, 5000)["ok"] and not Axle.loads(3400, 4100, -1, 100, 5000)["ok"], "cargo outside the deck is refused")
	var conserved := true
	var monotone := true
	for cargo in range(0, 11001, 500):
		var last_rear := -1
		for pos in range(0, 5001, 250):
			var r := Axle.loads(3400, 4100, cargo, pos, 5000)
			conserved = conserved and r["front"] + r["rear"] == 7500 + cargo
			monotone = monotone and r["rear"] >= last_rear
			last_rear = r["rear"]
	check(conserved and monotone, "axle loads add up exactly and rear load grows as cargo moves back")
	var d := fresh_drive()
	d.parked = true
	d.adjust_cargo(1000)
	check(not d.interact() and d.last_result["code"] == "axle_overload" and d.job == 0 and d.veh.cargo_kg == 0 and d.ledger.count() == 0 and d.clock.actions.is_empty(), "overloaded cargo position refuses to load and changes nothing")
	d.adjust_cargo(-1000)
	check(d.interact() and d.job == 1 and d.veh.cargo_kg == 8000, "corrected position loads")
	check(not d.adjust_cargo(250), "cargo cannot be moved once it is on board")

# ---------------------------------------------------------------- dynamics
func test_dynamics() -> void:
	var s = Spec.load_default()
	var e := vehicle(0)
	var l := vehicle(8000)
	full_throttle(e, 5.0)
	full_throttle(l, 5.0)
	check(e.speed > l.speed * 1.25 and l.speed > 3.0, "loaded truck accelerates more slowly than empty (%.1f vs %.1f m/s after 5 s)" % [l.speed, e.speed])
	check(e.pos.distance_to(Vector2.ZERO) > l.pos.distance_to(Vector2.ZERO) * 1.3, "loaded truck covers less ground in the same time")
	var ec := vehicle(0, 30.0, false, atan(0.04))
	var lc := vehicle(8000, 30.0, false, atan(0.04))
	full_throttle(ec, 20.0)
	full_throttle(lc, 20.0)
	check(lc.speed < ec.speed * 0.8 and lc.speed > 3.0, "on a 4%% climb the loaded truck is slower but still climbs (%.1f vs %.1f m/s)" % [lc.speed, ec.speed])
	var f := vehicle(8000)
	var last_gear := f.gear
	var monotone := true
	for i in 2400:
		f.step(DT, 1.0, 0.0, 0.0)
		monotone = monotone and f.gear >= last_gear
		last_gear = f.gear
	check(f.downshifts == 0 and f.upshifts <= 5 and monotone and f.gear >= 4, "full throttle upshifts steadily with no hunting (%d up, %d down)" % [f.upshifts, f.downshifts])
	var h := vehicle(8000)
	var changes: Array = []
	var prev := h.gear
	for i in 3600:
		h.step(DT, 0.35, 0.0, 0.0)
		if h.gear != prev:
			changes.append([i * DT, h.gear - prev])
			prev = h.gear
	var reversal := false
	for i in range(1, changes.size()):
		if changes[i][1] * changes[i - 1][1] < 0 and changes[i][0] - changes[i - 1][0] < 3.0:
			reversal = true
	check(not reversal and changes.size() <= 6, "steady part throttle does not alternate gears")
	var dry_l := stop_run(8000, 16.667, false)
	var dry_e := stop_run(0, 16.667, false)
	var wet_l := stop_run(8000, 16.667, true)
	var wet_e := stop_run(0, 16.667, true)
	var est_l: float = stop_estimate(s, 8000, 16.667, s.mu_dry)
	var est_e: float = stop_estimate(s, 0, 16.667, s.mu_dry)
	check(dry_l["d"] > est_l * 0.90 and dry_l["d"] < est_l * 1.02, "DRV01 loaded dry stop from 60 km/h %.1f m matches the closed form %.1f m" % [dry_l["d"], est_l])
	check(dry_e["d"] > est_e * 0.90 and dry_e["d"] < est_e * 1.02, "DRV01 empty dry stop from 60 km/h %.1f m matches the closed form %.1f m" % [dry_e["d"], est_e])
	check(dry_l["d"] > dry_e["d"] * 1.15, "loaded truck needs a longer braking distance than empty")
	check(wet_l["d"] > dry_l["d"] * 1.15 and wet_e["d"] > dry_e["d"] * 1.4, "wet road lengthens the stop (loaded %.1f to %.1f m, empty %.1f to %.1f m)" % [dry_l["d"], wet_l["d"], dry_e["d"], wet_e["d"]])
	check(near(wet_l["d"], wet_e["d"], wet_l["d"] * 0.10), "on a wet road both loads are grip-limited and stop in similar distance")
	check(dry_l["final"] == 0.0 and dry_l["min_speed"] >= 0.0 and wet_e["min_speed"] >= 0.0, "braking stops exactly and never reverses the truck")
	check(dry_e["max_dec"] <= s.mu_dry * 9.81 * 1.05 and wet_e["max_dec"] <= s.mu_wet * 9.81 * 1.05, "deceleration never exceeds tyre grip")
	var yard := stop_run(8000, 11.0, false)
	check(yard["d"] > 8.5 and yard["d"] < 14.0, "yard braking from 40 km/h stops in %.1f m, inside the 18 m bay" % yard["d"])
	var p := vehicle(8000, 30.0, false, atan(0.04))
	p.parked = true
	for i in 300:
		p.step(DT, 0.0, 0.0, 0.0)
	check(p.speed == 0.0 and p.pos == Vector2.ZERO, "parking brake holds on a 4% slope")
	var r := vehicle(0)
	r.reverse = true
	full_throttle(r, 8.0)
	check(r.speed < -2.0 and r.speed >= -3.5 - 0.01 and not r.toggle_reverse(), "reverse is limited to 3.5 m/s and cannot be toggled while moving")
	var br := vehicle(8000)
	br.speed = 10.0
	br.match_gear()
	for i in 90:
		br.step(DT, 0.0, 1.0, 0.0)
	var acc := vehicle(0)
	for i in 90:
		acc.step(DT, 1.0, 0.0, 0.0)
	check(br.pitch < -0.002 and acc.pitch > 0.002, "body dives under braking and squats under power")
	var sl := vehicle(0)
	var sh := vehicle(8000)
	for i in 240:
		sl.step(DT, 0.0, 0.0, 0.0)
		sh.step(DT, 0.0, 0.0, 0.0)
	check(sh.sag > sl.sag + 0.02, "springs settle lower under cargo (%.3f vs %.3f m)" % [sh.sag, sl.sag])

func test_steering() -> void:
	var v := vehicle(0)
	v.step(DT * 6.0, 0.0, 0.0, 1.0)
	check(v.wheel > 0.0 and v.wheel < v.steer_lock(0.0), "keyboard steering ramps instead of snapping")
	for i in 90:
		v.step(DT, 0.0, 0.0, 1.0)
	check(near(v.wheel, v.spec.lock_rad, 0.0001), "full lock is reached at standstill")
	for i in 120:
		v.step(DT, 0.0, 0.0, 0.0)
	check(near(v.wheel, 0.0, 0.0001), "steering self-centres")
	check(v.steer_lock(11.0) < v.steer_lock(0.0) * 0.6 and near(v.steer_lock(11.0), lerpf(0.55, 0.18, 11.0 / 15.0), 0.0001), "steering lock shrinks with speed")
	v.wheel = 0.4
	var ack := v.ackermann()
	var cot_diff := 1.0 / tan(ack.x) - 1.0 / tan(ack.y)
	check(ack.y > ack.x and near(cot_diff, v.spec.track_m / v.spec.wheelbase_m, 0.0001), "Ackermann: the inside wheel turns more and the geometry condition holds")
	var right := vehicle(0)
	right.speed = 6.0
	right.match_gear()
	var left := vehicle(0)
	left.speed = 6.0
	left.match_gear()
	for i in 120:
		right.step(DT, 0.2, 0.0, 1.0)
		left.step(DT, 0.2, 0.0, -1.0)
	check(right.yaw < -0.1 and right.pos.x > 0.5 and left.yaw > 0.1 and left.pos.x < -0.5, "D turns right and A turns left")
	var dry := vehicle(8000)
	var wet := vehicle(8000, 30.0, true)
	for t in [dry, wet]:
		t.speed = 11.0
		t.match_gear()
		t.wheel = 0.27
	for i in 60:
		dry.step(DT, 0.1, 0.0, 1.0)
		wet.step(DT, 0.1, 0.0, 1.0)
	check(wet.understeer and not dry.understeer and absf(wet.yaw) < absf(dry.yaw) * 0.85, "a wet road understeers where a dry road grips")
	var coast := vehicle(8000)
	var brake := vehicle(8000)
	for t in [coast, brake]:
		t.speed = 11.0
		t.match_gear()
		t.wheel = 0.27
	for i in 20:
		coast.step(DT, 0.0, 0.0, 1.0)
		brake.step(DT, 0.0, 1.0, 1.0)
	check(not coast.understeer and brake.understeer, "hard braking uses up grip that cornering needs")

# ---------------------------------------------------------------- collision
func test_collision() -> void:
	var w := Collision.new()
	w.add_box("a", 4.0, 0.0, 1.0, 1.0)
	check(w.query(Vector2.ZERO, 0.0, 1.25, 4.5).is_empty(), "box beside the truck is not a hit")
	w.add_box("b", 2.0, 0.0, 1.0, 1.0)
	var hit := w.query(Vector2.ZERO, 0.0, 1.25, 4.5)
	check(hit["id"] == "b" and hit["normal"].x < -0.9 and near(hit["depth"], 0.25, 0.001), "overlap reports the box, depth and a normal pointing at the truck")
	var w2 := Collision.new()
	w2.add_box("e", 5.0, 0.0, 0.5, 0.5)
	check(w2.query(Vector2.ZERO, PI * 0.5, 1.25, 4.5).is_empty(), "rotated truck touching a box is free")
	w2.add_box("f", 4.8, 0.0, 0.5, 0.5)
	check(not w2.query(Vector2.ZERO, PI * 0.5, 1.25, 4.5).is_empty(), "rotated truck overlapping a box is a hit")
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var missed := 0
	var phantom := 0
	for n in 300:
		var wc := Collision.new()
		var bx := rng.randf_range(-8.0, 8.0)
		var bz := rng.randf_range(-8.0, 8.0)
		var hx := rng.randf_range(0.3, 2.0)
		var hz := rng.randf_range(0.3, 2.0)
		wc.add_box("r", bx, bz, hx, hz)
		var yaw := rng.randf_range(-PI, PI)
		var cen := Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
		var ax := Collision.axes(yaw)
		var inside := false
		for i in 25:
			for j in 25:
				var pt := Vector2(bx - hx + 2.0 * hx * i / 24.0, bz - hz + 2.0 * hz * j / 24.0) - cen
				if absf(pt.dot(ax[1])) <= 1.25 and absf(pt.dot(ax[0])) <= 4.5:
					inside = true
		var sat := not wc.query(cen, yaw, 1.25, 4.5).is_empty()
		if inside and not sat:
			missed += 1
		if sat and not inside:
			phantom += 1
	check(missed == 0 and phantom < 12, "box test agrees with point sampling on 300 random poses (missed %d, grazing %d)" % [missed, phantom])
	var wall := Collision.new()
	wall.add_box("wall", 0.0, -20.0, 20.0, 0.5)
	var t := vehicle(8000, 11.0)
	t.world = wall
	t.speed = 11.0
	t.match_gear()
	var overlapped := false
	for i in 600:
		t.step(DT, 1.0, 0.0, 0.0)
		overlapped = overlapped or not wall.query(t.pos, t.yaw, 1.25, 4.5).is_empty()
	check(not overlapped and t.pos.y >= -15.0 - 0.001 and t.damage > 0.05 and not t.impact.is_empty(), "driving into a wall stops at the bumper and records damage %.0f%%" % (t.damage * 100.0))
	var thin := Collision.new()
	thin.add_box("thin", 0.0, -9.0, 5.0, 0.15)
	var q := vehicle(8000, 11.0)
	q.world = thin
	q.speed = 11.0
	q.match_gear()
	for i in 10:
		q.step(0.1, 1.0, 0.0, 0.0)
	check(q.pos.y >= -9.0 + 0.15 + 4.5 - 0.01, "a thin wall is not tunnelled even with a 0.1 s step")
	var e := vehicle(8000, 11.0)
	e.world = wall
	e.pos = Vector2(0, -14.9)
	e.reverse = true
	for i in 120:
		e.step(DT, 1.0, 0.0, 0.0)
	check(e.pos.y > -14.0 and e.speed < 0.0, "truck can reverse away from a wall after contact")
	var cones := Collision.new()
	cones.add_box("cone1", 0.0, -30.0, 0.2, 0.2, true)
	var c := vehicle(0, 11.0)
	c.world = cones
	for i in 600:
		c.step(DT, 1.0, 0.0, 0.0)
	var ev := c.drain_events()
	check(not cones.has_box("cone1") and c.pos.y < -35.0 and ev.size() == 1 and ev[0]["kind"] == "soft_hit", "a cone is knocked over and the truck drives on")

# ---------------------------------------------------------------- money and ledger
func test_money_and_ledger() -> void:
	check(Money.to_text(90000) == "INR 900" and Money.to_text(12345678) == "INR 1,23,456.78" and Money.to_text(-18000) == "-INR 180" and Money.to_text(100000000) == "INR 10,00,000", "rupee text uses Indian digit grouping")
	check(Money.group_indian(1234567) == "12,34,567" and Money.group_indian(999) == "999" and Money.group_indian(1000) == "1,000", "digit grouping")
	check(Money.round_div(5, 2) == 3 and Money.round_div(-5, 2) == -3 and Money.round_div(14999, 100) == 150 and Money.round_div(7, 2) == 4, "integer division rounds half away from zero")
	check(Money.is_whole(5) and Money.is_whole(5.0) and not Money.is_whole(5.5) and not Money.is_whole(INF) and not Money.is_whole("5"), "only whole numbers count as paise")
	var l := Ledger.new()
	var r1 := l.post("J01/K1/01", "owner", -18000, "J01", "toll")
	var r2 := l.post("J01/K1/01", "owner", -18000, "J01", "toll")
	var r3 := l.post("J01/K1/01", "owner", -19000, "J01", "toll")
	check(r1["status"] == "created" and r2["status"] == "replayed" and r3["status"] == "conflict" and l.count() == 1 and l.balance("owner") == -18000 and l.conflicts.size() == 1, "same event id: one entry, replay changes nothing, changed content is a logged conflict")
	check(l.post("x", "a", 12.5, "J", "r")["status"] == "invalid" and l.post("x", "a", 0, "J", "r")["status"] == "invalid" and l.post("", "a", 5, "J", "r")["status"] == "invalid" and l.post("y", "a", 18000.0, "J", "r")["status"] == "created", "fractional, zero and unnamed postings are refused")
	var copy := Ledger.new()
	check(copy.from_dict(JSON.parse_string(JSON.stringify(l.to_dict()))) and copy.balance("owner") == -18000 and copy.balance("a") == 18000 and copy.count() == 2, "ledger survives a JSON round trip with exact paise")
	var bad: Dictionary = JSON.parse_string(JSON.stringify(l.to_dict()))
	bad["entries"][1]["event_id"] = "J01/K1/01"
	var keep := Ledger.new()
	keep.post("K", "driver", 500, "J01", "x")
	check(not keep.from_dict(bad) and keep.balance("driver") == 500 and keep.count() == 1, "ledger with a duplicate event id is rejected and the old state is kept")
	var skip: Dictionary = JSON.parse_string(JSON.stringify(l.to_dict()))
	skip["entries"][1]["id"] = "L000005"
	check(not Ledger.new().from_dict(skip), "ledger with a gap in its entry numbers is rejected")
	var doc: Dictionary = JSON.parse_string('{"event_id":"J01/K1/01","kind":"toll_pass","job_id":"J01","plaza":"K1","direction":"out","fee_paise":18000,"payer":"owner"}')
	var lg := Ledger.new()
	var a1 := Toll.post_event(doc, lg, 0)
	var a2 := Toll.post_event(doc, lg, 5)
	var diff := doc.duplicate()
	diff["fee_paise"] = 22000
	var a3 := Toll.post_event(diff, lg, 6)
	var back := doc.duplicate()
	back["event_id"] = "J01/K1/02"
	back["direction"] = "back"
	var a4 := Toll.post_event(back, lg, 7)
	var emp := doc.duplicate()
	emp["event_id"] = "J02/K1/01"
	emp["job_id"] = "J02"
	emp["payer"] = "employer"
	Toll.post_event(emp, lg, 8)
	check(a1["status"] == "created" and a2["status"] == "replayed" and a3["status"] == "conflict" and a4["status"] == "created" and lg.balance("owner") == -36000 and lg.balance("employer") == -18000 and lg.balance("driver") == 0, "PAY01 brief message: one debit, replay ignored, conflict rejected, return crossing is separate, employee toll goes to the employer")

# ---------------------------------------------------------------- one delivery, one payment
func test_delivery_payment() -> void:
	var d := fresh_drive()
	check(d.contract.id == "J01" and d.contract.state == "at_pickup" and fresh_drive(7).contract.id == "J07", "job ids are stable and sequential")
	d.interact()
	var minutes_loaded := d.clock.minutes
	place(d, Drive.DELIVERY)
	d.veh.parked = false
	check(not d.interact() and d.last_result["code"] == "moving", "cannot unload with the brake off")
	d.veh.parked = true
	check(d.interact() and d.job == 2 and d.pay == 900 and d.ledger.balance("driver") == 90000 and d.contract.state == "settled", "unloading at B pays the driver fee once")
	var entries := d.ledger.count()
	var minutes := d.clock.minutes
	check(not d.interact() and d.ledger.balance("driver") == 90000 and d.ledger.count() == entries and d.clock.minutes == minutes, "second Enter pays nothing and adds no time")
	var again := d.contract.settle(d.ledger, 99)
	check(again["status"] == "replayed" and d.ledger.balance("driver") == 90000 and not d.contract.deliver(), "settlement replay returns the same receipt and a second unload is refused")
	check(near(minutes - minutes_loaded, 20.0, 0.01) and near(minutes_loaded - 480.0, 25.0, 0.5), "loading and unloading each advance the business clock once")
	var o := fresh_drive(1, "owner")
	deliver_all(o)
	check(o.ledger.balance("owner") == 800000 and o.ledger.balance("driver") == 0 and o.contract.payer() == "owner", "owner-driver job books freight revenue to the owner, not a driver fee")
	var broken := fresh_drive()
	broken.interact()
	broken.ledger.post("J01/payment", "driver", 123, "J01", "freight payment")
	place(broken, Drive.DELIVERY)
	check(not broken.interact() and broken.last_result["code"] == "payment_pending" and broken.contract.state == "delivered" and broken.veh.cargo_kg == 0, "a conflicting payment record leaves the job delivered and unpaid")
	var cut := fresh_drive()
	cut.interact()
	place(cut, Drive.DELIVERY)
	cut.contract.go("at_receiver")
	cut.contract.deliver()
	cut.veh.cargo_kg = 0
	cut.clock.advance_action("J01/unload", 20)
	var snap: Dictionary = JSON.parse_string(JSON.stringify(cut.save_dict()))
	var resumed := fresh_drive()
	check(resumed.restore(snap) and resumed.contract.state == "delivered" and resumed.ledger.count() == 0, "SAVE01 a save taken between unloading and payment restores as delivered")
	resumed.park_timer = 99.0
	check(resumed.interact() and resumed.pay == 900 and not resumed.interact() and resumed.ledger.count() == 1, "retrying payment from the delivery proof pays exactly once")
	var c := fresh_drive()
	check(c.contract.cancel() and not c.contract.can("settled") and c.contract.settle(c.ledger, 0)["status"] == "rejected" and c.ledger.count() == 0, "a cancelled job cannot be paid")
	var loaded := fresh_drive()
	loaded.interact()
	check(not loaded.contract.cancel(), "a loaded job cannot be cancelled")

# ---------------------------------------------------------------- tolls
func drive_through(d: Drive, from_z: float, to_z: float, speed: float) -> void:
	d.veh.pos = Vector2(-3.5, from_z)
	d.veh.yaw = 0.0 if to_z < from_z else PI
	d.veh.speed = speed
	d.veh.parked = false
	d.veh.match_gear()
	var steps := int(absf(to_z - from_z) / (speed * DT)) + 1
	for i in steps:
		d.step(DT, 0.0, 0.0, 0.0)

func test_tolls() -> void:
	var d := fresh_drive()
	d.interact()
	drive_through(d, 12.0, -12.0, 6.0)
	check(d.ledger.balance("employer") == -18000 and d.ledger.balance("driver") == 0 and d.toll.seq == 1 and d.ledger.has_event("J01/Y1/01"), "employee-mode toll is debited once to the employer, never to the driver")
	var entries := d.ledger.count()
	drive_through(d, 12.0, -12.0, 6.0)
	check(d.ledger.count() == entries and d.ledger.balance("employer") == -18000, "driving the same crossing again while the plaza is still disarmed adds no debit")
	var t := Toll.new()
	var l := Ledger.new()
	var seq := [[2.0, -1.0], [-1.0, 1.0], [1.0, -2.0], [-2.0, 3.0]]
	for step in seq:
		t.update(step[0], step[1], "J01", "owner", l, 0)
	check(l.count() == 1 and l.balance("owner") == -18000, "wobbling over the line charges once")
	t.update(3.0, -20.0, "J01", "owner", l, 0)
	var res := t.update(-20.0, 4.0, "J01", "owner", l, 0)
	check(l.count() == 2 and res["event"]["direction"] == "back" and res["event"]["event_id"] == "J01/Y1/02" and l.balance("owner") == -36000, "PAY01 after clearing the plaza, the return crossing is a separate debit with a fresh id")
	var dd := fresh_drive()
	dd.interact()
	drive_through(dd, 6.0, -6.0, 5.0)
	var snap: Dictionary = JSON.parse_string(JSON.stringify(dd.save_dict()))
	var r := fresh_drive()
	check(r.restore(snap) and r.toll.seq == 1 and not r.toll.armed and r.ledger.balance("employer") == -18000, "toll state and receipt survive a save and load")
	drive_through(r, 4.0, -8.0, 5.0)
	check(r.ledger.balance("employer") == -18000 and r.toll.seq == 1, "reloading next to the plaza does not charge a second time")
	var tamper: Dictionary = JSON.parse_string(JSON.stringify(dd.save_dict()))
	tamper["toll"]["seq"] = 2
	check(not fresh_drive().restore(tamper), "a toll counter that disagrees with the receipts is rejected")
	var o := fresh_drive(1, "owner")
	o.interact()
	drive_through(o, 8.0, -8.0, 6.0)
	check(o.ledger.balance("owner") == -18000 and o.ledger.balance("employer") == 0, "owner-driver pays the toll from the owner's account")

# ---------------------------------------------------------------- saves
func same_state(a: Drive, b: Drive) -> bool:
	var x: Dictionary = JSON.parse_string(JSON.stringify(a.save_dict()))
	var y: Dictionary = JSON.parse_string(JSON.stringify(b.save_dict()))
	return JSON.stringify(x["ledger"]) == JSON.stringify(y["ledger"]) and JSON.stringify(x["contract"]) == JSON.stringify(y["contract"]) and JSON.stringify(x["toll"]) == JSON.stringify(y["toll"]) and JSON.stringify(x["cargo"]) == JSON.stringify(y["cargo"]) and JSON.stringify(x["knocked"]) == JSON.stringify(y["knocked"]) and near(x["clock"]["minutes"], y["clock"]["minutes"], 0.001) and near(x["x"], y["x"], 0.001) and near(x["z"], y["z"], 0.001) and near(x["angle"], y["angle"], 0.001)

func roundtrip(d: Drive) -> Drive:
	SaveStore.delete_all(SAVE_PATH)
	var w := SaveStore.write(SAVE_PATH, d.save_dict())
	var rd := SaveStore.read(SAVE_PATH)
	var n := fresh_drive()
	if not w["ok"] or not rd["ok"] or not n.restore(rd["payload"]):
		return null
	return n

func test_save_integrity() -> void:
	var d := fresh_drive()
	var n := roundtrip(d)
	check(n != null and same_state(d, n), "SAVE01 a new run survives save and load")
	d.interact()
	n = roundtrip(d)
	check(n != null and same_state(d, n) and n.job == 1 and n.veh.cargo_kg == 8000 and n.parked and n.speed == 0.0, "a loaded run restores with its cargo, parked")
	drive_through(d, 10.0, -10.0, 6.0)
	d.veh.speed = 0.0
	d.veh.parked = true
	n = roundtrip(d)
	check(n != null and same_state(d, n) and n.ledger.balance("employer") == -18000, "a run after a toll restores its receipt")
	d.veh.pos = Drive.DELIVERY
	d.veh.yaw = 0.0
	d.park_timer = 99.0
	d.interact()
	n = roundtrip(d)
	check(n != null and same_state(d, n) and n.pay == 900 and n.contract.state == "settled" and n.ledger.count() == 2, "a settled run restores its payment")
	var base := d.save_dict()
	var pristine := JSON.stringify(d.save_dict())
	var cases := {}
	var m: Dictionary
	m = JSON.parse_string(JSON.stringify(base)); m["ledger"]["entries"][1]["amount_paise"] = 90001; cases["payment amount edited"] = m
	m = JSON.parse_string(JSON.stringify(base)); m["ledger"]["entries"].remove_at(1); cases["payment removed"] = m
	m = JSON.parse_string(JSON.stringify(base)); m["paid"] = 5000; cases["paid summary edited"] = m
	m = JSON.parse_string(JSON.stringify(base)); m["x"] = NAN; cases["not a number"] = m
	m = JSON.parse_string(JSON.stringify(base)); m["x"] = 500.0; cases["outside the yard"] = m
	m = JSON.parse_string(JSON.stringify(base)); m["contract"]["state"] = "flying"; cases["unknown state"] = m
	m = JSON.parse_string(JSON.stringify(base)); m["job_seq"] = 3; cases["job counter mismatch"] = m
	m = JSON.parse_string(JSON.stringify(base)); m["cargo"]["kg"] = 8000; cases["cargo after delivery"] = m
	m = JSON.parse_string(JSON.stringify(base)); m["contract"]["delivered_proof"] = ""; cases["missing delivery proof"] = m
	m = JSON.parse_string(JSON.stringify(base)); m["clock"]["actions"].erase("J01/unload"); cases["unload time missing"] = m
	m = JSON.parse_string(JSON.stringify(base)); m["v"] = 3; cases["future layout"] = m
	m = JSON.parse_string(JSON.stringify(base)); m["vehicle"]["fuel_l"] = 9999.0; cases["fuel over capacity"] = m
	var all_rejected := true
	var untouched := true
	var victim := fresh_drive()
	var before := JSON.stringify(victim.save_dict())
	for key in cases:
		var ok: bool = victim.restore(cases[key])
		if ok:
			all_rejected = false
			printerr("   accepted a bad save: ", key)
		untouched = untouched and JSON.stringify(victim.save_dict()) == before
	check(all_rejected, "SAVE01 %d kinds of damaged or edited save are rejected" % cases.size())
	check(untouched and JSON.stringify(d.save_dict()) == pristine, "a rejected save leaves the running game untouched")
	var loaded := fresh_drive()
	loaded.interact()
	var over: Dictionary = JSON.parse_string(JSON.stringify(loaded.save_dict()))
	over["contract"]["cargo_pos_mm"] = 4500
	check(not fresh_drive().restore(over), "a save that moves the load into an axle overload is rejected")
	SaveStore.delete_all(SAVE_PATH)
	var first := fresh_drive()
	var second := fresh_drive()
	second.interact()
	SaveStore.write(SAVE_PATH, first.save_dict())
	SaveStore.write(SAVE_PATH, second.save_dict())
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ_WRITE)
	f.seek(f.get_length() - 20)
	f.store_string("tampered-tampered-")
	f.close()
	var rec := SaveStore.read(SAVE_PATH)
	var probe := fresh_drive()
	check(rec["ok"] and rec["source"] == ".bak" and rec["recovered"] and probe.restore(rec["payload"]) and probe.job == 0, "SAVE01 a damaged save falls back to the previous good one")
	var t := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	t.store_string(FileAccess.get_file_as_string(SAVE_PATH + ".bak").substr(0, 90))
	t.close()
	check(SaveStore.read(SAVE_PATH)["source"] == ".bak", "a truncated save falls back to the previous good one")
	SaveStore.delete_all(SAVE_PATH)
	SaveStore.write(SAVE_PATH, first.save_dict())
	var c1 := SaveStore.write(SAVE_PATH, second.save_dict(), "tmp")
	var r1 := SaveStore.read(SAVE_PATH)
	check(not c1["ok"] and r1["ok"] and r1["save_seq"] == 2 and r1["payload"]["job"] == 1, "a crash after the temp file was verified still recovers the newest save")
	SaveStore.delete_all(SAVE_PATH)
	SaveStore.write(SAVE_PATH, first.save_dict())
	SaveStore.write(SAVE_PATH, first.save_dict(), "backup")
	var r2 := SaveStore.read(SAVE_PATH)
	check(r2["ok"] and r2["save_seq"] == 2 and not FileAccess.file_exists(SAVE_PATH), "a crash between backup and rename leaves a readable save")
	check(SaveStore.write(SAVE_PATH, second.save_dict())["save_seq"] == 3 and SaveStore.read(SAVE_PATH)["payload"]["job"] == 1, "saving again after recovery continues the sequence")
	SaveStore.delete_all(SAVE_PATH)
	var fnew := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	var txt := SaveStore.build_text(first.save_dict(), 1).replace('"version":2', '"version":99')
	fnew.store_string(txt)
	fnew.close()
	check(not SaveStore.read(SAVE_PATH)["ok"] and "newer" in SaveStore.read(SAVE_PATH)["error"], "a save from a newer game version is refused with a clear message")
	SaveStore.delete_all(SAVE_PATH)
	var v1 := {"v": 1, "x": -3.5, "z": 40.0, "angle": 0.1, "rev": false, "job": 1, "paid": 0}
	var fv := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	fv.store_string(JSON.stringify(v1))
	fv.close()
	var rv := SaveStore.read(SAVE_PATH)
	var mg := fresh_drive()
	check(rv["ok"] and rv["legacy"] and mg.restore(rv["payload"]) and mg.job == 1 and mg.veh.cargo_kg == 8000 and near(mg.pos.y, 40.0, 0.001) and mg.parked, "starter (version 1) saves still load and migrate")
	var v1p := {"v": 1, "x": -3.5, "z": -104.0, "angle": 0.0, "rev": false, "job": 2, "paid": 900}
	var mp := fresh_drive()
	check(mp.restore(v1p) and mp.pay == 900 and mp.ledger.balance("driver") == 90000 and mp.contract.state == "settled" and not mp.interact(), "a paid starter save migrates to one ledger payment and cannot pay again")
	check(not fresh_drive().restore({"v": 1, "x": -3.5, "z": 40.0, "angle": 0.0, "rev": false, "job": 1, "paid": 900}), "a starter save with an invalid payment is rejected")

# ---------------------------------------------------------------- clocks
func test_clock() -> void:
	var a := Clock.trip_minutes([[12, 1, 60], [18, 6, 60]], 20)
	var b := Clock.trip_minutes([[12, 1, 45], [18, 6, 60]])
	check(near(a["moving"], 30.0, 1e-9) and near(a["world"], 140.0, 1e-9) and near(a["represented_km"], 120.0, 1e-9), "CLK01 reference trip: 30 driven minutes, 140 business minutes with the meal, 120 represented km")
	check(near(b["moving"], 34.0, 1e-9) and near(b["world"], 124.0, 1e-9), "reference trip at 45 km/h through the detailed part: 34 and 124 minutes")
	check(not Clock.trip_minutes([[1, 0.5, 60]])["ok"] and not Clock.trip_minutes([[1, 1, 0]])["ok"], "invalid trip input is refused")
	var segs := [[12000.0, 1.0], [18000.0, 6.0]]
	var c := Clock.new()
	var start := c.minutes
	var s := 0.0
	var v := 60.0 / 3.6
	for i in 108000:
		var n := s + v * DT
		c.advance_route(DT, s, n, v, segs)
		s = n
	check(near(c.real_s, 1800.0, 0.5) and near(c.driven_m, 30000.0, 1.0) and near(c.represented_m, 120000.0, 5.0) and near(c.minutes - start, 120.0, 0.05), "CLK01 driving the fixture at 60 km/h takes 30 real minutes, covers 30 km and advances 120 business minutes")
	check(c.advance_action("J01/meal", 20.0) and not c.advance_action("J01/meal", 20.0) and near(c.minutes - start, 140.0, 0.05), "a meal advances the business clock once, so the total is 140 minutes")
	var d := Clock.new()
	var s2 := 0.0
	var v2 := 45.0 / 3.6
	var ticks := 0
	while s2 < 30000.0:
		var sp := v2 if s2 < 12000.0 else v
		var n2 := s2 + sp * DT
		d.advance_route(DT, s2, n2, sp, segs)
		s2 = n2
		ticks += 1
	check(near(d.minutes - 480.0, 124.0, 0.2) and near(d.real_s / 60.0, 34.0, 0.1), "mixed speeds: 34 driven minutes and 124 business minutes")
	var e := Clock.new()
	e.advance_route(1.0, 11990.0, 12010.0, 20.0, segs)
	check(near(e.driven_m, 20.0, 1e-6) and near(e.represented_m, 70.0, 1e-6) and near(e.minutes - 480.0, 3.5 / 60.0, 1e-9), "a step across a scale boundary is split in two")
	check(Clock.effective_scale(6.0, 0.5) == 1.0 and Clock.effective_scale(6.0, 5.0) == 6.0 and near(Clock.effective_scale(6.0, 3.25), 3.5, 1e-9), "business time eases to 1:1 at low speed")
	var q := Clock.new()
	q.advance_drive(1.0, 0.0, 0.0, 6.0)
	check(near(q.minutes - 480.0, 1.0 / 60.0, 1e-9) and q.represented_m == 0.0, "standing still advances the business clock 1:1")
	var rt := Clock.new()
	rt.advance_action("x", 5.0)
	var rc := Clock.new()
	check(rc.from_dict(JSON.parse_string(JSON.stringify(rt.to_dict()))) and not rc.advance_action("x", 5.0) and near(rc.minutes, 485.0, 1e-9), "clock actions survive a reload without repeating")

func test_economy_fixture() -> void:
	var tolls := 40000
	var out := Economy.leg_contribution_paise(800000, 120000, 4000, tolls, 12000, 9000, 300)
	var empty_back := Economy.leg_contribution_paise(0, 120000, 5000, tolls, 0, 9000, 300)
	var loaded_back := Economy.leg_contribution_paise(650000, 120000, 4000, tolls, 0, 9000, 300)
	check(out == 442000 and out + empty_back == 150000 and out + loaded_back == 746000, "JOB01 owner fixture: INR 4,420 out, INR 1,500 with an empty return, INR 7,460 with a loaded return")
	check(Economy.fuel_cost_paise(120000, 4000, 9000) == 270000 and Economy.fuel_cost_paise(120000, 5000, 9000) == 216000, "diesel cost in paise")

func test_controls() -> void:
	Controls.install()
	Controls.install()
	var all := true
	for action in Controls.TABLE:
		all = all and InputMap.has_action(action) and not InputMap.action_get_events(action).is_empty()
	check(all, "every input action is registered with at least one binding")
	var has_pad := true
	for action in ["throttle", "brake", "steer_left", "steer_right", "reverse", "park", "interact", "camera", "rear_view"]:
		var pad := false
		for ev in InputMap.action_get_events(action):
			pad = pad or ev is InputEventJoypadButton or ev is InputEventJoypadMotion
		has_pad = has_pad and pad
	check(has_pad, "driving actions have controller bindings")
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = KEY_ENTER
	var up := InputEventKey.new()
	up.pressed = false
	up.keycode = KEY_ENTER
	var jb := InputEventJoypadButton.new()
	jb.pressed = true
	jb.button_index = JOY_BUTTON_Y
	check(Controls.press_action(e) == "interact" and Controls.press_action(up) == "" and Controls.press_action(jb) == "reverse", "key and controller presses map to actions")
