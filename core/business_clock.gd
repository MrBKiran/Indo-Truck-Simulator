extends RefCounted
# Two clocks and two distances. Physics runs in real seconds and driven metres. The business
# clock and the represented distance may run faster on a compressed route segment (a 1:6 segment
# means one driven kilometre represents six). Loading, rest and meals advance the business clock
# exactly once per action id, so a replayed action cannot add time twice.

const NO_SCALE_SPEED := 1.5     # m/s: at or below this, business time runs 1:1 (queues, yards)
const FULL_SCALE_SPEED := 5.0   # m/s: at or above this, the full segment scale applies

var minutes := 480.0            # business minutes since midnight of day 1 (a new game starts 08:00)
var real_s := 0.0
var driven_m := 0.0
var represented_m := 0.0
var actions := {}               # action_id -> minutes advanced
var error := ""

static func effective_scale(scale: float, speed: float) -> float:
	if scale <= 1.0:
		return 1.0
	var t := clampf((absf(speed) - NO_SCALE_SPEED) / (FULL_SCALE_SPEED - NO_SCALE_SPEED), 0.0, 1.0)
	return lerpf(1.0, scale, t)

# One physics step inside a single segment. Represented distance always uses the full scale.
func advance_drive(dt: float, dist_m: float, speed: float, scale: float) -> void:
	real_s += dt
	driven_m += absf(dist_m)
	represented_m += absf(dist_m) * maxf(scale, 1.0)
	minutes += dt / 60.0 * effective_scale(scale, speed)

# One physics step along a route from s0 to s1 metres, split at segment boundaries.
# segments is an ordered list of [length_m, scale] pairs starting at route position 0.
func advance_route(dt: float, s0: float, s1: float, speed: float, segments: Array) -> void:
	var lo := minf(s0, s1)
	var hi := maxf(s0, s1)
	var span := hi - lo
	if span <= 0.0:
		advance_drive(dt, 0.0, speed, scale_at(segments, lo))
		return
	var start := 0.0
	for seg in segments:
		var end: float = start + float(seg[0])
		var a := maxf(lo, start)
		var b := minf(hi, end)
		if b > a:
			advance_drive(dt * (b - a) / span, b - a, speed, float(seg[1]))
		start = end

static func scale_at(segments: Array, s: float) -> float:
	var start := 0.0
	for seg in segments:
		start += float(seg[0])
		if s < start:
			return float(seg[1])
	return float(segments[segments.size() - 1][1]) if not segments.is_empty() else 1.0

# Advances the business clock once for this action id. Returns false if it already happened.
func advance_action(action_id: String, mins: float) -> bool:
	if action_id.is_empty() or mins < 0.0 or actions.has(action_id):
		return false
	actions[action_id] = mins
	minutes += mins
	return true

func stamp() -> int:
	return int(floorf(minutes))

func text() -> String:
	var total := stamp()
	return "Day %d  %02d:%02d" % [total / 1440 + 1, (total % 1440) / 60, total % 60]

# Reference arithmetic for a fixture route. segments: [km, scale, km/h] triples.
# Returns the minutes spent moving, the business minutes including stops, and represented km.
static func trip_minutes(segments: Array, stopped_min: float = 0.0) -> Dictionary:
	var moving := 0.0
	var world := 0.0
	var represented := 0.0
	for seg in segments:
		var km := float(seg[0])
		var scale := float(seg[1])
		var kmh := float(seg[2])
		if km < 0.0 or scale < 1.0 or kmh <= 0.0:
			return {"ok": false}
		var mins := 60.0 * km / kmh
		moving += mins
		world += mins * scale
		represented += km * scale
	return {"ok": true, "moving": moving, "world": world + stopped_min, "represented_km": represented}

func to_dict() -> Dictionary:
	return {"minutes": minutes, "real_s": real_s, "driven_m": driven_m,
		"represented_m": represented_m, "actions": actions.duplicate()}

func from_dict(d: Dictionary) -> bool:
	for k in ["minutes", "real_s", "driven_m", "represented_m"]:
		var v: Variant = d.get(k)
		if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(v) or v < 0.0:
			error = "clock field %s is invalid" % k
			return false
	var acts: Variant = d.get("actions")
	if typeof(acts) != TYPE_DICTIONARY:
		error = "clock actions are invalid"
		return false
	var fresh := {}
	for key in acts:
		var m: Variant = acts[key]
		if typeof(key) != TYPE_STRING or typeof(m) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(m) or m < 0.0:
			error = "clock action is invalid"
			return false
		fresh[key] = float(m)
	minutes = float(d["minutes"])
	real_s = float(d["real_s"])
	driven_m = float(d["driven_m"])
	represented_m = float(d["represented_m"])
	actions = fresh
	error = ""
	return true
