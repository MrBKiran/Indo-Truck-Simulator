extends RefCounted
# A deterministic regional weather sequence for the pilot (Chitradurga station, IMD 1991-2020 normals as quoted in
# the design document section 19). Wet and dry days follow a two-state Markov chain whose long-run wet fraction is the
# month's rainy days / calendar days and whose persistence is a design choice (0.55). A wet day has one afternoon
# shower. Everything is a pure function of the seed and the business time, so a reload in the middle of a shower
# resumes the same rain, the same cloud and the same wet road (test WX 01). Nothing is rolled per frame.

const MONTH_DAYS := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
const RAIN_DAYS := [0.2, 0.4, 0.6, 2.9, 4.5, 5.5, 8.6, 8.8, 6.6, 7.6, 2.7, 0.8]
const RAIN_MM := [1.5, 3.7, 7.3, 45.1, 77.7, 74.9, 82.5, 96.3, 107.4, 151.9, 53.4, 8.9]
const T_MAX := [29.9, 32.4, 35.3, 36.2, 34.8, 30.5, 28.4, 28.1, 29.3, 29.7, 28.8, 28.5]
const T_MIN := [16.7, 18.8, 21.4, 22.7, 22.5, 21.7, 21.1, 20.7, 20.6, 20.1, 18.3, 16.5]
const MONTH_NAMES := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const PERSISTENCE := 0.55
const RAMP_UP_MIN := 8.0
const RAMP_DOWN_MIN := 10.0
const DRY_OUT_MIN := 90.0              # how long the road takes to dry after the rain stops
const CLOUD_BUILD_MIN := 75.0
const CLOUD_CLEAR_MIN := 45.0
const VIS_CLEAR_M := 520.0
const VIS_RAIN_M := 230.0
const VIS_MIST_M := 95.0

var seed_value := 1
var start_doy := 43
var mist_k := 0.0                      # how thick winter morning mist gets here (core/season.gd), 0 to 1
var forced: Array = []                 # [{"start", "end", "k"}] showers asked for by the player (F4), absolute minutes
var _wet := PackedByteArray()          # cache: 1 when day i is wet

func _init(seed_in: int = 1, start_doy_in: int = 43) -> void:
	seed_value = seed_in
	start_doy = start_doy_in

static func month_of(doy: int) -> int:
	var d := doy - 1
	for m in 12:
		if d < int(MONTH_DAYS[m]):
			return m
		d -= int(MONTH_DAYS[m])
	return 11

func doy_of_day(day: int) -> int:
	return (start_doy - 1 + day) % 365 + 1

static func _u01(seed_in: int, day: int, salt: int) -> float:
	var x: int = (seed_in * 2654435761 + day * 40503 + salt * 9973 + 12345) & 0x7fffffff
	x = (((x >> 16) ^ x) * 0x45d9f3b) & 0x7fffffff
	x = (((x >> 16) ^ x) * 0x45d9f3b) & 0x7fffffff
	x = (x >> 16) ^ x
	return float(x & 0xffffff) / 16777216.0

func p_wet(day: int) -> float:
	var m := month_of(doy_of_day(day))
	return clampf(float(RAIN_DAYS[m]) / float(MONTH_DAYS[m]), 0.0, 1.0)

func is_wet_day(day: int) -> bool:
	if day < 0:
		return false
	while _wet.size() <= day:
		var d := _wet.size()
		var p := p_wet(d)
		var u := _u01(seed_value, d, 1)
		var wet := false
		if p <= 0.0:
			wet = false
		elif p >= 1.0:
			wet = true
		elif d == 0:
			wet = u < p
		else:
			var q := PERSISTENCE if _wet[d - 1] == 1 else p * (1.0 - PERSISTENCE) / (1.0 - p)
			wet = u < q
		_wet.append(1 if wet else 0)
	return _wet[day] == 1

# The day's one shower in absolute business minutes: {"start", "end", "k"} or {} on a dry day.
func shower(day: int) -> Dictionary:
	if not is_wet_day(day):
		return {}
	var m := month_of(doy_of_day(day))
	var mm_per_day := float(RAIN_MM[m]) / maxf(float(RAIN_DAYS[m]), 0.1)
	var start := float(day) * 1440.0 + 750.0 + 420.0 * _u01(seed_value, day, 2)         # 12:30 to 19:30
	var length := 25.0 + 85.0 * _u01(seed_value, day, 3)
	var k := clampf(mm_per_day / 12.0, 0.4, 1.0) * (0.7 + 0.3 * _u01(seed_value, day, 4))
	return {"start": start, "end": start + length, "k": k}

func force_shower(now_min: float, length_min := 50.0, k := 0.8) -> void:
	forced.append({"start": now_min, "end": now_min + length_min, "k": k})

func clear_forced() -> void:
	forced.clear()

static func _rain_of(w: Dictionary, t: float) -> float:
	if w.is_empty() or t < float(w["start"]) or t > float(w["end"]):
		return 0.0
	return float(w["k"]) * clampf((t - float(w["start"])) / RAMP_UP_MIN, 0.0, 1.0) * clampf((float(w["end"]) - t) / RAMP_DOWN_MIN, 0.0, 1.0)

static func _cloud_of(w: Dictionary, t: float) -> float:
	if w.is_empty():
		return 0.0
	var s := float(w["start"])
	var e := float(w["end"])
	var top := 0.55 + 0.4 * float(w["k"])
	if t < s - CLOUD_BUILD_MIN or t > e + CLOUD_CLEAR_MIN:
		return 0.0
	if t < s:
		return top * (t - (s - CLOUD_BUILD_MIN)) / CLOUD_BUILD_MIN
	if t <= e:
		return top
	return top * (1.0 - (t - e) / CLOUD_CLEAR_MIN)

static func _wetness_of(w: Dictionary, t: float) -> float:
	if w.is_empty() or t < float(w["start"]):
		return 0.0
	if t <= float(w["end"]):
		return clampf((t - float(w["start"])) / 6.0, 0.0, 1.0)
	return clampf(1.0 - (t - float(w["end"])) / DRY_OUT_MIN, 0.0, 1.0)

# Mist on winter mornings (December and January), thickest at sunrise and gone by about half past nine.
func mist(minutes: float) -> float:
	var day := int(floorf(minutes / 1440.0))
	if mist_k <= 0.0 or not month_of(doy_of_day(day)) in [0, 11]:
		return 0.0
	var h := fposmod(minutes, 1440.0) / 60.0
	return mist_k * (0.35 + 0.65 * _u01(seed_value, day, 5)) * smoothstep(3.0, 6.0, h) * (1.0 - smoothstep(7.2, 9.6, h))

# The weather at a business time (minutes since midnight of day 1).
func at(minutes: float) -> Dictionary:
	var day := int(floorf(minutes / 1440.0))
	var windows: Array = [shower(day)]
	if day > 0:
		windows.append(shower(day - 1))                 # last night's rain is still drying
	windows.append_array(forced)
	var rain := 0.0
	var cloud := 0.0
	var wet := 0.0
	for w: Dictionary in windows:
		rain = maxf(rain, _rain_of(w, minutes))
		cloud = maxf(cloud, _cloud_of(w, minutes))
		wet = maxf(wet, _wetness_of(w, minutes))
	var m := month_of(doy_of_day(day))
	var hour := fposmod(minutes, 1440.0) / 60.0
	var f := 0.5 + 0.5 * cos(TAU * (hour - 15.0) / 24.0)
	var temp := lerpf(float(T_MIN[m]), float(T_MAX[m]), f) - 4.0 * rain
	var state := "Clear"
	if rain > 0.55:
		state = "Rain"
	elif rain > 0.05:
		state = "Shower"
	elif wet > 0.25:
		state = "Wet road"
	elif cloud > 0.35:
		state = "Cloudy"
	var fog := mist(minutes)
	if fog > 0.25 and rain <= 0.05:
		state = "Morning mist"
	return {"rain": rain, "cloud": maxf(cloud, 0.5 * fog), "mist": fog, "wetness": wet, "temp_c": temp, "state": state,
		"visibility_m": minf(lerpf(VIS_CLEAR_M, VIS_RAIN_M, clampf(rain * 1.2, 0.0, 1.0)), lerpf(VIS_CLEAR_M, VIS_MIST_M, sqrt(fog))), "month": m}

# Friction coefficient for a wetness between dry and wet.
static func grip(mu_dry: float, mu_wet: float, wetness: float) -> float:
	return lerpf(mu_dry, mu_wet, clampf(wetness, 0.0, 1.0))
