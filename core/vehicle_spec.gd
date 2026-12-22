extends RefCounted
# Typed truck preset built from data/trucks.json. Units: kg, m, s, N, Nm, rpm, L.
# `errors` lists every problem found; a spec with errors must not be used.

const Data = preload("res://core/data.gd")

var id := ""
var display_name := ""
var errors: Array[String] = []

var tare_kg := 0
var gvw_cap_kg := 0
var front_empty_kg := 0
var rear_empty_kg := 0
var front_cap_kg := 0
var rear_cap_kg := 0
var length_m := 9.0
var width_m := 2.5
var height_m := 3.6
var wheelbase_m := 5.0
var ref_to_front := 2.6
var ref_to_rear := 2.4
var track_m := 2.02
var cg_empty := 1.15
var cg_cargo := 1.9

var idle_rpm := 750.0
var governed_rpm := 2800.0
var launch_rpm := 1150.0
var torque_rpm := PackedFloat64Array()
var torque_nm := PackedFloat64Array()
var gears := PackedFloat64Array()
var reverse_ratio := 6.5
var final_drive := 4.5
var efficiency := 0.9
var tyre_r := 0.5
var engine_inertia := 0.6
var rot_mass := 300.0
var eb_base := 40.0
var eb_per_rpm := 0.04
var shift_dwell := 0.9
var shift_cut := 0.35
var up_min := 1500.0
var up_max := 2250.0
var down_min := 950.0
var down_max := 1250.0

var brake_force_max := 85000.0
var brake_ramp_up := 0.25
var brake_release := 0.12
var park_decel := 6.0
var brake_eff := 0.95
var crr := 0.008
var cd_a := 5.0

var lock_rad := 0.55
var lock_rad_hi := 0.18
var speed_ref := 15.0
var steer_rate := 1.35
var centre_rate := 2.2
var wheel_turns := 8.0

var k_front := 600000.0
var k_rear := 1200000.0
var pitch_gain := 0.012
var roll_gain := 0.010
var mu_dry := 0.8
var mu_wet := 0.5

var tank_l := 200.0
var start_l := 160.0
var l_per_kwh := 0.25
var idle_l_per_h := 2.5

# What the business side and the model need to know about the truck.
var cargo_pos_mm := 3500            # where the middle of a load sits behind the front axle
var body := "open"                  # open, box, reefer, tanker, tipper or container
var size := "medium"                # light, medium or heavy
var axles := 2                      # 3: the two rear axles count as one group
var model := {}                     # options for core/truck_model.gd
var price_paise := 0
var crew_day_paise := 0             # what a hired driver brings in on an ordinary day, after diesel and tolls

static func load_default(truck_id: String = "rigid_4x2_unbranded"):
	var file := Data.trucks()
	var spec = load("res://core/vehicle_spec.gd").new()
	if not file["ok"]:
		spec.errors.append(file["error"])
		return spec
	var all: Variant = file["data"].get("trucks")
	if typeof(all) != TYPE_DICTIONARY or not all.has(truck_id):
		spec.errors.append("unknown truck " + truck_id)
		return spec
	spec.build(truck_id, full_def(all, truck_id))
	return spec

# A truck may name a "base" truck and list only what differs from it.
static func full_def(all: Dictionary, truck_id: String) -> Dictionary:
	var d: Dictionary = all[truck_id]
	if not d.has("base"):
		return d
	var out: Dictionary = (all[String(d["base"])] as Dictionary).duplicate(true)
	_merge(out, d)
	return out

static func _merge(into: Dictionary, d: Dictionary) -> void:
	for k in d:
		if typeof(d[k]) == TYPE_DICTIONARY and typeof(into.get(k)) == TYPE_DICTIONARY:
			_merge(into[k], d[k])
		else:
			into[k] = d[k]

static func all_ids() -> Array:
	var file := Data.trucks()
	return file["data"]["trucks"].keys() if file["ok"] else []

# "3-axle tanker, up to 17.6 t"
func short_text() -> String:
	return "%d-axle, %s, up to %.1f t" % [axles, BODY_TEXT.get(body, body), payload_kg() / 1000.0]

const BODY_TEXT := {"open": "open body", "box": "closed box", "reefer": "refrigerated box", "tanker": "tanker", "tipper": "tipper", "container": "container carrier"}

# The heaviest load that breaks no axle or gross limit with the load in its usual place.
func payload_kg() -> int:
	var share := float(cargo_pos_mm) / float(wheelbase_mm())
	return int(minf(minf((rear_cap_kg - rear_empty_kg) / share, (front_cap_kg - front_empty_kg) / maxf(1.0 - share, 0.001)), float(gvw_cap_kg - tare_kg)))

func wheelbase_mm() -> int:
	return roundi(wheelbase_m * 1000.0)

# Engine torque in Nm at an engine speed, linearly interpolated, zero outside the curve.
func torque_at(rpm: float) -> float:
	var n := torque_rpm.size()
	if n == 0 or rpm <= torque_rpm[0]:
		return torque_nm[0] if n > 0 else 0.0
	if rpm >= torque_rpm[n - 1]:
		return torque_nm[n - 1]
	for i in range(1, n):
		if rpm <= torque_rpm[i]:
			var t := (rpm - torque_rpm[i - 1]) / (torque_rpm[i] - torque_rpm[i - 1])
			return lerpf(torque_nm[i - 1], torque_nm[i], t)
	return 0.0

func _num(d: Dictionary, path: String, fallback: float) -> float:
	var cur: Variant = d
	for key in path.split("."):
		if typeof(cur) != TYPE_DICTIONARY or not cur.has(key):
			errors.append("missing " + path)
			return fallback
		cur = cur[key]
	if typeof(cur) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(cur):
		errors.append("not a number: " + path)
		return fallback
	return float(cur)

func build(truck_id: String, d: Dictionary) -> void:
	id = truck_id
	display_name = String(d.get("name", truck_id))
	tare_kg = roundi(_num(d, "tare_kg", 0))
	gvw_cap_kg = roundi(_num(d, "gvw_cap_kg", 0))
	front_empty_kg = roundi(_num(d, "axle_empty_kg.front", 0))
	rear_empty_kg = roundi(_num(d, "axle_empty_kg.rear", 0))
	front_cap_kg = roundi(_num(d, "axle_cap_kg.front", 0))
	rear_cap_kg = roundi(_num(d, "axle_cap_kg.rear", 0))
	length_m = _num(d, "dimensions_m.length", length_m)
	width_m = _num(d, "dimensions_m.width", width_m)
	height_m = _num(d, "dimensions_m.height", height_m)
	wheelbase_m = _num(d, "dimensions_m.wheelbase", wheelbase_m)
	ref_to_front = _num(d, "dimensions_m.ref_to_front_axle", ref_to_front)
	ref_to_rear = _num(d, "dimensions_m.ref_to_rear_axle", ref_to_rear)
	track_m = _num(d, "dimensions_m.track", track_m)
	cg_empty = _num(d, "cg_height_m.empty", cg_empty)
	cg_cargo = _num(d, "cg_height_m.cargo", cg_cargo)
	idle_rpm = _num(d, "powertrain.idle_rpm", idle_rpm)
	governed_rpm = _num(d, "powertrain.governed_rpm", governed_rpm)
	launch_rpm = _num(d, "powertrain.launch_rpm", launch_rpm)
	reverse_ratio = _num(d, "powertrain.reverse", reverse_ratio)
	final_drive = _num(d, "powertrain.final_drive", final_drive)
	efficiency = _num(d, "powertrain.efficiency", efficiency)
	tyre_r = _num(d, "powertrain.tyre_radius_m", tyre_r)
	engine_inertia = _num(d, "powertrain.engine_inertia_kgm2", engine_inertia)
	rot_mass = _num(d, "powertrain.rotating_mass_kg", rot_mass)
	eb_base = _num(d, "powertrain.engine_brake_nm.base", eb_base)
	eb_per_rpm = _num(d, "powertrain.engine_brake_nm.per_rpm", eb_per_rpm)
	shift_dwell = _num(d, "powertrain.shift.min_dwell_s", shift_dwell)
	shift_cut = _num(d, "powertrain.shift.torque_cut_s", shift_cut)
	up_min = _num(d, "powertrain.shift.up_rpm_min", up_min)
	up_max = _num(d, "powertrain.shift.up_rpm_max", up_max)
	down_min = _num(d, "powertrain.shift.down_rpm_min", down_min)
	down_max = _num(d, "powertrain.shift.down_rpm_max", down_max)
	brake_force_max = _num(d, "brakes.service_force_max_n", brake_force_max)
	brake_ramp_up = _num(d, "brakes.ramp_up_s", brake_ramp_up)
	brake_release = _num(d, "brakes.release_s", brake_release)
	park_decel = _num(d, "brakes.park_decel_mps2", park_decel)
	brake_eff = _num(d, "brakes.efficiency", brake_eff)
	crr = _num(d, "resistance.crr", crr)
	cd_a = _num(d, "resistance.cd_a_m2", cd_a)
	lock_rad = _num(d, "steering.lock_rad", lock_rad)
	lock_rad_hi = _num(d, "steering.lock_rad_at_speed", lock_rad_hi)
	speed_ref = _num(d, "steering.speed_ref_mps", speed_ref)
	steer_rate = _num(d, "steering.rate_rad_s", steer_rate)
	centre_rate = _num(d, "steering.centre_rate_rad_s", centre_rate)
	wheel_turns = _num(d, "steering.wheel_turns_rad", wheel_turns)
	k_front = _num(d, "suspension.spring_front_n_per_m", k_front)
	k_rear = _num(d, "suspension.spring_rear_n_per_m", k_rear)
	pitch_gain = _num(d, "suspension.pitch_gain_rad_per_mps2", pitch_gain)
	roll_gain = _num(d, "suspension.roll_gain_rad_per_mps2", roll_gain)
	mu_dry = _num(d, "tyres.mu_dry", mu_dry)
	mu_wet = _num(d, "tyres.mu_wet", mu_wet)
	tank_l = _num(d, "fuel.tank_l", tank_l)
	start_l = _num(d, "fuel.start_l", start_l)
	l_per_kwh = _num(d, "fuel.l_per_kwh", l_per_kwh)
	idle_l_per_h = _num(d, "fuel.idle_l_per_h", idle_l_per_h)
	cargo_pos_mm = int(d.get("cargo_pos_mm", cargo_pos_mm))
	model = d.get("model", {})
	body = String(model.get("body", body))
	axles = int(model.get("axles", axles))
	size = String(d.get("size", size))
	price_paise = int(d.get("price_paise", 0))
	crew_day_paise = int(d.get("crew_day_paise", 0))
	_read_curves(d)
	_validate()

func _read_curves(d: Dictionary) -> void:
	var pt: Variant = d.get("powertrain", {})
	var curve: Variant = pt.get("torque_curve_nm") if typeof(pt) == TYPE_DICTIONARY else null
	if typeof(curve) != TYPE_ARRAY or curve.size() < 2:
		errors.append("torque curve needs at least two points")
	else:
		for p in curve:
			if typeof(p) != TYPE_ARRAY or p.size() != 2:
				errors.append("torque curve point is not [rpm, Nm]")
				continue
			torque_rpm.append(float(p[0]))
			torque_nm.append(float(p[1]))
	var g: Variant = pt.get("gears") if typeof(pt) == TYPE_DICTIONARY else null
	if typeof(g) != TYPE_ARRAY or g.is_empty():
		errors.append("gears missing")
	else:
		for r in g:
			gears.append(float(r))

func _validate() -> void:
	if tare_kg <= 0 or gvw_cap_kg < tare_kg:
		errors.append("tare and gross limit are inconsistent")
	if front_empty_kg + rear_empty_kg != tare_kg:
		errors.append("empty axle loads (%d + %d) must add up to tare %d" % [front_empty_kg, rear_empty_kg, tare_kg])
	if front_empty_kg > front_cap_kg or rear_empty_kg > rear_cap_kg:
		errors.append("an empty axle load is over its cap")
	if absf(ref_to_front + ref_to_rear - wheelbase_m) > 0.001:
		errors.append("axle offsets must add up to the wheelbase")
	for i in range(1, torque_rpm.size()):
		if torque_rpm[i] <= torque_rpm[i - 1]:
			errors.append("torque curve rpm must increase")
	for i in range(1, gears.size()):
		if gears[i] >= gears[i - 1]:
			errors.append("gear ratios must decrease")
	if tyre_r <= 0.0 or final_drive <= 0.0 or efficiency <= 0.0 or efficiency > 1.0:
		errors.append("drivetrain values must be positive")
	if mu_wet <= 0.0 or mu_wet > mu_dry:
		errors.append("wet grip must be positive and no higher than dry grip")
	if not torque_rpm.is_empty() and governed_rpm > torque_rpm[torque_rpm.size() - 1] + 0.5:
		errors.append("governed rpm is beyond the torque curve")
