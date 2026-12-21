extends RefCounted
# A driver for tests, the road benchmark and the X-key demo. It steers and brakes the same Vehicle the player
# drives (pure pursuit on the rear axle, speed from path curvature and the road's game speed), so what it proves
# about the road is true for a real truck on that road. It does not cheat: it only sets throttle, brake and steering.
#
# plan = RoadMap.drive_plan(steps): {"pts", "kmh", "edge", "fwd"}.

const Vehicle = preload("res://core/vehicle.gd")

const LAT_ACC := 1.5          # comfortable cornering acceleration, m/s^2
const BRAKE_ACC := 1.3        # planned braking, m/s^2
const LOOK_AHEAD_M := 140.0
const CRUISE_FRACTION := 0.9  # of the road's game speed

var veh: Vehicle
var pts := PackedVector3Array()
var kmh := PackedFloat32Array()
var edge := PackedInt32Array()
var kappa := PackedFloat32Array()
var cum := PackedFloat32Array()
var idx := 0                  # path segment the truck is on
var done := false
var cross_track := 0.0        # metres to the right of the path (negative = left)
var max_cross := 0.0
var end_speed := 0.0
var speed_cap := INF          # set by the caller each step: the fastest the road ahead (a slower vehicle in the lane) allows

func start(v: Vehicle, plan: Dictionary, stop_at_end := true) -> void:
	veh = v
	pts = plan["pts"]
	kmh = plan["kmh"]
	edge = plan["edge"]
	end_speed = 0.0 if stop_at_end else 6.0
	idx = 0
	done = false
	max_cross = 0.0
	cum = PackedFloat32Array()
	cum.resize(pts.size())
	var s := 0.0
	for i in pts.size():
		if i > 0:
			s += Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).length()
		cum[i] = s
	_curvature()
	# Start from the stretch of the path nearest the truck, wherever on the path that is.
	var p := rear_point()
	var best := INF
	for i in pts.size() - 1:
		var a := Vector2(pts[i].x, pts[i].z)
		var ab := Vector2(pts[i + 1].x, pts[i + 1].z) - a
		var l2 := ab.length_squared()
		var t := 0.0 if l2 < 0.000001 else clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best - 0.01:
			best = d
			idx = i

func length() -> float:
	return cum[cum.size() - 1] if cum.size() > 0 else 0.0

# Turning rate of the path (1/m) at each point, averaged over about 20 m so the speed plan is calm.
func _curvature() -> void:
	var n := pts.size()
	var raw := PackedFloat32Array()
	raw.resize(n)
	for i in range(1, n - 1):
		var a := Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z)
		var b := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z)
		var l := (a.length() + b.length()) * 0.5
		if a.length() < 0.001 or b.length() < 0.001:
			continue
		raw[i] = absf(a.angle_to(b)) / maxf(l, 0.001)
	kappa = PackedFloat32Array()
	kappa.resize(n)
	for i in n:
		var m := 0.0
		for j in range(maxi(i - 2, 0), mini(i + 3, n)):
			m = maxf(m, raw[j])
		kappa[i] = m

func rear_point() -> Vector2:
	return veh.pos - veh.forward_vec(veh.yaw) * veh.spec.ref_to_rear

# Moves `idx` to the segment nearest the rear axle, never backwards. Returns the signed distance to the right.
func _locate(p: Vector2) -> void:
	var best := INF
	var best_i := idx
	var last := mini(idx + 40, pts.size() - 2)
	for i in range(idx, last + 1):
		var a := Vector2(pts[i].x, pts[i].z)
		var b := Vector2(pts[i + 1].x, pts[i + 1].z)
		var ab := b - a
		var l2 := ab.length_squared()
		var t := 0.0 if l2 < 0.000001 else clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
			best_i = i
	idx = best_i
	var a := Vector2(pts[idx].x, pts[idx].z)
	var b := Vector2(pts[idx + 1].x, pts[idx + 1].z)
	var ab := (b - a).normalized()
	var right := Vector2(-ab.y, ab.x)             # left of travel (tx, tz) is (tz, -tx), so right is (-tz, tx)
	cross_track = (p - a).dot(right)
	max_cross = maxf(max_cross, absf(cross_track))

func _point_at(s: float) -> Vector2:
	var n := pts.size()
	var i := idx
	while i < n - 2 and cum[i + 1] < s:
		i += 1
	var seg := cum[i + 1] - cum[i]
	var t := 0.0 if seg < 0.001 else clampf((s - cum[i]) / seg, 0.0, 1.0)
	return Vector2(pts[i].x, pts[i].z).lerp(Vector2(pts[i + 1].x, pts[i + 1].z), t)

# Fastest speed from which the truck can still meet every limit on the path ahead.
func target_speed(p: Vector2) -> float:
	var n := pts.size()
	var here := cum[idx] + Vector2(pts[idx].x, pts[idx].z).distance_to(p)
	var best := INF
	var i := idx
	while i < n and cum[i] - here < LOOK_AHEAD_M:
		var ahead := maxf(cum[i] - here, 0.0)
		var cap := float(kmh[i]) / 3.6 * CRUISE_FRACTION
		if kappa[i] > 0.0005:
			cap = minf(cap, sqrt(LAT_ACC / kappa[i]))
		best = minf(best, sqrt(cap * cap + 2.0 * BRAKE_ACC * ahead))
		i += 1
	var left := cum[n - 1] - here
	best = minf(best, sqrt(end_speed * end_speed + 2.0 * BRAKE_ACC * maxf(left - 1.0, 0.0)))
	return maxf(best, 1.0 if left > 4.0 else 0.0)       # never plan to stop short of the end

# Returns {"throttle", "brake", "steer"} for this physics step.
func command() -> Dictionary:
	if done or pts.size() < 2:
		return {"throttle": 0.0, "brake": 1.0, "steer": 0.0}
	var p := rear_point()
	_locate(p)
	var v := maxf(veh.speed, 0.0)
	var look := clampf(4.0 + 0.9 * v, 6.0, 26.0)
	var here := cum[idx] + Vector2(pts[idx].x, pts[idx].z).distance_to(p)
	var target := _point_at(minf(here + look, cum[cum.size() - 1]))
	var d := target - p
	var f := veh.forward_vec(veh.yaw)
	var r := Vector2(-f.y, f.x)                   # right of the heading (left of travel (tx, tz) is (tz, -tx))
	var alpha := atan2(d.dot(r), d.dot(f))
	var delta := atan(2.0 * veh.spec.wheelbase_m * sin(alpha) / maxf(d.length(), 0.5))
	var steer := clampf(delta / veh.steer_lock(veh.speed), -1.0, 1.0)
	var want := minf(target_speed(p), speed_cap)
	var thr := 0.0
	var brk := 0.0
	if v < want - 0.3:
		thr = clampf((want - v) / 2.0, 0.0, 1.0)
	elif v > want + 0.3:
		brk = clampf((v - want) / 2.5, 0.0, 1.0)
	var left := cum[cum.size() - 1] - (cum[idx] + Vector2(pts[idx].x, pts[idx].z).distance_to(p))
	if left < 3.0 and v < 0.6:
		done = true
	return {"throttle": thr, "brake": brk, "steer": steer}
