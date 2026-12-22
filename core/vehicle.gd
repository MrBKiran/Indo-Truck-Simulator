extends RefCounted
# Vehicle state and dynamics for a two-axle rigid, driven at a fixed 60 Hz step.
# Longitudinal: engine torque curve, six-speed automatic with hysteresis, traction limited by
# the loaded rear axle, rolling and air resistance, grade, engine and service brakes, air-brake lag.
# Lateral: kinematic bicycle about the rear axle, speed-sensitive steering lock, and a friction
# circle that shares grip between braking and cornering (so a wet road understeers earlier).
# Contact: swept oriented-box test against a Collision world, in sub-steps so nothing tunnels.
# All inputs are 0..1 (steer -1..1). Units are kg, m, s, N, Nm, rpm, rad.

const Spec = preload("res://core/vehicle_spec.gd")
const Collision = preload("res://core/collision.gd")
const Axle = preload("res://core/axle.gd")

const G := 9.81
const RHO := 1.2
const MAX_SUBSTEP_M := 0.12

var spec: Spec
var world: Collision = null

# Pose and motion. pos is the model origin (between the axles), x east and z south in the yard.
var pos := Vector2.ZERO
var yaw := 0.0
var speed := 0.0
var wheel := 0.0
var reverse := false
var parked := true
var gear := 1
var rpm := 0.0
var brake_level := 0.0
var shift_timer := 0.0
var since_shift := 99.0

# Load. Changing either recomputes the static axle loads.
var cargo_kg := 0:
	set(v):
		cargo_kg = v
		_refresh_axle()
var cargo_pos_mm := 3500:
	set(v):
		cargo_pos_mm = v
		_refresh_axle()

# Environment.
var grade := 0.0                # road slope in the direction of travel, radians, uphill positive
var ref_y := NAN                # height of the road under the truck; lets the contact test ignore boxes on another level
var ref_edge := -1              # the map road the truck was last on (-1 = none); keeps it on its own road where two overlap
var mu := 0.8                   # tyre-road friction coefficient
var speed_limit := 11.0         # forward governor, m/s
var reverse_limit := 3.5

# Consumables and wear.
var fuel_l := 0.0
var odo_m := 0.0
var damage := 0.0
var grip_k := 1.0               # worn tyres hold less, worn brakes pull less, a tired engine burns more (1 = as new)
var brake_k := 1.0
var burn_k := 1.0

# Telemetry, read by the HUD and the tests.
var accel := 0.0
var lat_accel := 0.0
var pitch := 0.0
var roll := 0.0
var sag := 0.0
var slipping := false
var understeer := false
var upshifts := 0
var downshifts := 0
var impact := {}
var events: Array = []

var _axle := {}
var _rear_frac := 0.55

func _init(spec_in: Spec) -> void:
	spec = spec_in
	fuel_l = spec.start_l
	mu = spec.mu_dry
	rpm = spec.idle_rpm
	_refresh_axle()

# Changes the truck under the driver; the pose stays, the load must be off.
func set_spec(spec_in: Spec) -> void:
	spec = spec_in
	cargo_kg = 0
	cargo_pos_mm = spec.cargo_pos_mm
	rpm = spec.idle_rpm
	gear = 1
	wheel = 0.0
	fuel_l = minf(fuel_l, spec.tank_l)
	_refresh_axle()

func _refresh_axle() -> void:
	if spec == null:
		return
	_axle = Axle.loads(spec.front_empty_kg, spec.rear_empty_kg, cargo_kg, clampi(cargo_pos_mm, 0, spec.wheelbase_mm()), spec.wheelbase_mm())
	_rear_frac = float(_axle["rear"]) / float(maxi(_axle["gross"], 1))

func axle_loads() -> Dictionary:
	return _axle

func total_mass() -> float:
	return float(spec.tare_kg + cargo_kg)

func cg_height() -> float:
	var m := total_mass()
	return (spec.tare_kg * spec.cg_empty + cargo_kg * spec.cg_cargo) / m

func forward_vec(yaw_angle: float) -> Vector2:
	return Vector2(-sin(yaw_angle), -cos(yaw_angle))

func toggle_reverse() -> bool:
	if absf(speed) < 0.1:
		reverse = not reverse
		return true
	return false

func rpm_for_gear(g: int, v: float) -> float:
	return absf(v) / spec.tyre_r * spec.gears[g - 1] * spec.final_drive * 30.0 / PI

func steer_lock(v: float) -> float:
	var t := clampf(absf(v) / spec.speed_ref, 0.0, 1.0)
	return lerpf(spec.lock_rad, spec.lock_rad_hi, t)

# Left and right road-wheel angles (positive = right). The inside wheel turns more.
func ackermann() -> Vector2:
	if absf(wheel) < 0.00001:
		return Vector2(wheel, wheel)
	var radius := spec.wheelbase_m / tan(absf(wheel))
	var inner := atan(spec.wheelbase_m / maxf(radius - spec.track_m * 0.5, 0.01))
	var outer := atan(spec.wheelbase_m / (radius + spec.track_m * 0.5))
	if wheel > 0.0:
		return Vector2(outer, inner)
	return Vector2(-inner, -outer)

# Picks the highest gear that keeps the engine above the shift-down speed, as the automatic would.
func match_gear() -> void:
	var top := spec.gears.size()
	gear = 1
	for g in range(top, 0, -1):
		if rpm_for_gear(g, speed) >= spec.down_max + 100.0:
			gear = g
			break

func set_surface(wet: bool) -> void:
	mu = spec.mu_wet if wet else spec.mu_dry

# Largest braking force the system can use right now, limited by hardware and by grip.
func brake_force_cap() -> float:
	return minf(spec.brake_force_max * brake_k, spec.brake_eff * mu * total_mass() * G)

func step(dt: float, throttle: float, brake_in: float, steer_in: float) -> void:
	throttle = clampf(throttle, 0.0, 1.0)
	brake_in = clampf(brake_in, 0.0, 1.0)
	steer_in = clampf(steer_in, -1.0, 1.0)
	_steer(dt, steer_in)
	var v0 := speed
	var m := total_mass()
	var rate := (1.0 / spec.brake_ramp_up) if brake_in > brake_level else (1.0 / spec.brake_release)
	brake_level = move_toward(brake_level, brake_in, rate * dt)
	slipping = false
	if parked:
		rpm = spec.idle_rpm
		speed = move_toward(speed, 0.0, spec.park_decel * dt)
		_finish(dt, v0, m)
		return
	if reverse:
		gear = 1
	else:
		_auto_shift(dt, throttle)
	var ratio := (spec.reverse_ratio if reverse else spec.gears[gear - 1]) * spec.final_drive
	var dir := -1.0 if reverse else 1.0
	var wheel_rpm := absf(speed) / spec.tyre_r * ratio * 30.0 / PI
	var slip_rpm := spec.idle_rpm + (spec.launch_rpm - spec.idle_rpm) * minf(1.0, throttle * 2.0)
	rpm = clampf(maxf(wheel_rpm, slip_rpm), spec.idle_rpm, spec.governed_rpm)
	# Governor fades the throttle out as the speed limit is approached.
	var limit := reverse_limit if reverse else speed_limit
	var thr := throttle * clampf((limit - speed * dir) / 0.8, 0.0, 1.0)
	if shift_timer > 0.0 or fuel_l <= 0.0:
		thr = 0.0
	var torque := spec.torque_at(rpm) * thr
	var f_drive := torque * ratio * spec.efficiency / spec.tyre_r * dir
	# Traction is limited by grip on the driven rear axle, which carries more when loaded.
	var n_rear := m * G * _rear_frac + m * accel * cg_height() / spec.wheelbase_m
	n_rear = maxf(n_rear, 0.1 * m * G)
	var f_trac := mu * n_rear
	if absf(f_drive) > f_trac:
		f_drive = signf(f_drive) * f_trac
		slipping = true
	var f_grade := -m * G * sin(grade)
	var m_eq := m + spec.rot_mass + spec.engine_inertia * ratio * ratio / (spec.tyre_r * spec.tyre_r)
	var v_free := speed + (f_drive + f_grade) / m_eq * dt
	# Everything that always opposes motion is applied last, so it can stop the truck but never reverse it.
	var f_diss := spec.crr * m * G * cos(grade) + 0.5 * RHO * spec.cd_a * speed * speed
	if throttle < 0.05 and absf(speed) > 0.5 and wheel_rpm > spec.idle_rpm * 1.2 and shift_timer <= 0.0:
		f_diss += (spec.eb_base + spec.eb_per_rpm * rpm) * ratio * spec.efficiency / spec.tyre_r * (1.0 - throttle)
	f_diss += brake_level * brake_force_cap()
	speed = move_toward(v_free, 0.0, f_diss / m_eq * dt)
	_burn_fuel(dt, torque)
	_finish(dt, v0, m)

func _steer(dt: float, s: float) -> void:
	var lock := steer_lock(speed)
	var target := s * lock
	var turning_in := absf(target) > absf(wheel) and target * wheel >= 0.0
	wheel = move_toward(wheel, target, (spec.steer_rate if turning_in else spec.centre_rate) * dt)
	wheel = clampf(wheel, -lock, lock)

func _auto_shift(dt: float, throttle: float) -> void:
	since_shift += dt
	if shift_timer > 0.0:
		shift_timer -= dt
		return
	var v := absf(speed)
	if v < 0.3 and throttle < 0.05:
		gear = 1
		return
	if since_shift < spec.shift_dwell:
		return
	var top := spec.gears.size()
	var up_rpm := lerpf(spec.up_min, spec.up_max, throttle)
	var down_rpm := lerpf(spec.down_min, spec.down_max, throttle)
	var cur := rpm_for_gear(gear, v)
	if gear < top and cur > up_rpm:
		if rpm_for_gear(gear + 1, v) >= down_rpm + 60.0:
			_shift_to(gear + 1)
	elif gear > 1 and cur < down_rpm and v > 0.3:
		var g := gear - 1
		while g > 1 and rpm_for_gear(g, v) < down_rpm:
			g -= 1
		_shift_to(g)

func _shift_to(g: int) -> void:
	if g > gear:
		upshifts += 1
	else:
		downshifts += 1
	gear = g
	shift_timer = spec.shift_cut
	since_shift = 0.0

func _burn_fuel(dt: float, torque: float) -> void:
	var power_kw := maxf(torque * rpm * PI / 30.0 / 1000.0, 0.0)
	var litres := (power_kw * spec.l_per_kwh + spec.idle_l_per_h) * burn_k / 3600.0 * dt
	fuel_l = maxf(fuel_l - litres, 0.0)

func _finish(dt: float, v0: float, m: float) -> void:
	accel = (speed - v0) / dt
	_move(dt)
	_suspension(dt, m)

func _move(dt: float) -> void:
	var kappa := tan(wheel) / spec.wheelbase_m
	# Grip is shared between braking/accelerating and cornering (friction circle).
	var grip := mu * G
	var lat_cap := sqrt(maxf(grip * grip - accel * accel, 0.0))
	var kmax := lat_cap / maxf(speed * speed, 0.01)
	understeer = absf(kappa) > kmax
	var k := clampf(kappa, -kmax, kmax)
	lat_accel = speed * absf(speed) * k
	var dist := absf(speed) * dt
	var n := clampi(ceili(dist / MAX_SUBSTEP_M), 1, 24)
	var sub := dt / n
	var yw := yaw
	var rear := pos - forward_vec(yw) * spec.ref_to_rear
	var half_w := spec.width_m * 0.5
	var half_l := spec.length_m * 0.5
	var escaping := world != null and not world.query(pos, yw, half_w, half_l, ref_y).is_empty()
	var moved := 0.0
	for i in n:
		var new_yaw := yw - speed * k * sub
		var mid := yw - 0.5 * speed * k * sub
		var new_rear := rear + forward_vec(mid) * (speed * sub)
		var new_pos := new_rear + forward_vec(new_yaw) * spec.ref_to_rear
		if world != null and not escaping:
			var hit := world.query(new_pos, new_yaw, half_w, half_l, ref_y)
			if not hit.is_empty():
				if not _on_contact(hit):
					break
		rear = new_rear
		yw = new_yaw
		pos = new_pos
		moved += absf(speed * sub)
	yaw = wrapf(yw, -PI, PI)
	odo_m += moved

# Returns true if the move may continue (a soft obstacle was knocked over).
func _on_contact(hit: Dictionary) -> bool:
	var vn := absf(speed)
	if hit["soft"]:
		world.remove_box(hit["id"])
		events.append({"kind": "soft_hit", "id": hit["id"], "speed": vn})
		damage = minf(1.0, damage + 0.0005)
		return true
	impact = {"id": hit["id"], "speed": vn}
	events.append({"kind": "impact", "id": hit["id"], "speed": vn})
	damage = minf(1.0, damage + pow(vn / 20.0, 2.0) * clampf(total_mass() / 15500.0, 0.5, 1.5))
	speed = 0.0 if vn < 0.4 else -speed * 0.12
	return false

func _suspension(dt: float, m: float) -> void:
	var df := float(_axle["front"] - spec.front_empty_kg) * G / spec.k_front
	var dr := float(_axle["rear"] - spec.rear_empty_kg) * G / spec.k_rear
	var static_pitch := (dr - df) / spec.wheelbase_m
	var load_scale := clampf(m / 15500.0, 0.6, 1.4)
	var pitch_target := static_pitch + accel * spec.pitch_gain * load_scale
	var roll_target := lat_accel * spec.roll_gain * cg_height() / 1.5
	var a := 1.0 - exp(-dt * 7.0)
	pitch += (pitch_target - pitch) * a
	roll += (roll_target - roll) * a
	sag += ((df + dr) * 0.5 - sag) * (1.0 - exp(-dt * 3.0))

func drain_events() -> Array:
	var out := events
	events = []
	return out

# Brings a restored vehicle to rest with the brake on. Pose and load are set by the caller.
func rest() -> void:
	speed = 0.0
	wheel = 0.0
	brake_level = 0.0
	parked = true
	gear = 1
	rpm = spec.idle_rpm
	accel = 0.0
	lat_accel = 0.0
	shift_timer = 0.0
	since_shift = 99.0
	events = []
