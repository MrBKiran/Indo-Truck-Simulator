extends RefCounted
# Time of day to light. Pure maths with no scene access: the road scene reads the numbers and sets the sun, the sky
# colours, the fog and the headlights. The sun path is the textbook solar-geometry formula for the pilot's latitude
# (about 13.7 N, near Sira) and Indian Standard Time, which puts solar noon a little after 12:20 at 76.9 E. It is a
# game lighting model, not an almanac: no equation of time, no refraction beyond the usual -0.83 degree rise line.

const LAT_DEG := 13.7
const LON_DEG := 76.9
const IST_MERIDIAN := 82.5
const NOON_MIN := 720.0 + (IST_MERIDIAN - LON_DEG) * 4.0

# elevation (deg), sky top, sky horizon, ground horizon, ground bottom, light colour, light energy, ambient colour, ambient energy, fog
const KEYS := [
	[-14.0, "060b1a", "16213a", "0d1426", "070b14", "9fb4e0", 0.10, "6f84b8", 0.22, "141c30"],
	[-6.0, "1a2a4f", "5a4a68", "2a2f4a", "10162a", "c8a0a0", 0.05, "7d7fb0", 0.26, "453f58"],
	[-1.0, "34507d", "e08a5a", "b06a54", "4a4a52", "ff9a5a", 0.35, "c9a58a", 0.36, "c98a68"],
	[6.0, "4f86c0", "f1c898", "dcb48f", "9c8f80", "ffc48a", 0.85, "f6dcc0", 0.52, "e8cbaa"],
	[20.0, "4b8cc8", "d6e5e3", "c9dde0", "a8b8b0", "fff1d8", 1.05, "fff4e4", 0.62, "c9dde0"],
]
const OVERCAST := Color("8d97a0")
const MOON_AZ_DEG := 250.0              # the fixed bearing of the faint night light

static func day_of_year(total_minutes: float, start_doy: int) -> int:
	return (start_doy - 1 + int(floorf(total_minutes / 1440.0))) % 365 + 1

static func declination_deg(doy: int) -> float:
	return 23.44 * sin(deg_to_rad(360.0 / 365.0 * float(doy - 81)))

# Hour angle in degrees: 0 at solar noon, negative in the morning.
static func hour_angle_deg(minute_of_day: float) -> float:
	return (minute_of_day - NOON_MIN) / 4.0

static func elevation_deg(minute_of_day: float, doy: int) -> float:
	var phi := deg_to_rad(LAT_DEG)
	var dec := deg_to_rad(declination_deg(doy))
	var h := deg_to_rad(hour_angle_deg(minute_of_day))
	return rad_to_deg(asin(clampf(sin(phi) * sin(dec) + cos(phi) * cos(dec) * cos(h), -1.0, 1.0)))

# Azimuth in degrees clockwise from north.
static func azimuth_deg(minute_of_day: float, doy: int) -> float:
	var phi := deg_to_rad(LAT_DEG)
	var dec := deg_to_rad(declination_deg(doy))
	var h := deg_to_rad(hour_angle_deg(minute_of_day))
	var a := atan2(sin(h), cos(h) * sin(phi) - tan(dec) * cos(phi))
	return fposmod(rad_to_deg(a) + 180.0, 360.0)

# [sunrise, sunset] in minutes after midnight, the sun's upper edge on the horizon.
static func sun_times(doy: int) -> Array:
	var phi := deg_to_rad(LAT_DEG)
	var dec := deg_to_rad(declination_deg(doy))
	var c := (sin(deg_to_rad(-0.83)) - sin(phi) * sin(dec)) / (cos(phi) * cos(dec))
	var half := rad_to_deg(acos(clampf(c, -1.0, 1.0))) * 4.0
	return [NOON_MIN - half, NOON_MIN + half]

# Unit vector from the scene towards the sun (x east, y up, z south, as the road map's frame).
static func sun_vector(el_deg: float, az_deg: float) -> Vector3:
	var e := deg_to_rad(el_deg)
	var a := deg_to_rad(az_deg)
	return Vector3(cos(e) * sin(a), sin(e), -cos(e) * cos(a))

static func _key_color(k: Array, i: int) -> Color:
	return Color(String(k[i]))

static func _lerp_keys(el: float) -> Dictionary:
	var lo: Array = KEYS[0]
	var hi: Array = KEYS[KEYS.size() - 1]
	if el <= float(lo[0]):
		hi = lo
	elif el >= float(hi[0]):
		lo = hi
	else:
		for i in KEYS.size() - 1:
			if el >= float(KEYS[i][0]) and el <= float(KEYS[i + 1][0]):
				lo = KEYS[i]
				hi = KEYS[i + 1]
				break
	var t := 0.0 if hi == lo else (el - float(lo[0])) / (float(hi[0]) - float(lo[0]))
	return {
		"sky_top": _key_color(lo, 1).lerp(_key_color(hi, 1), t),
		"sky_horizon": _key_color(lo, 2).lerp(_key_color(hi, 2), t),
		"ground_horizon": _key_color(lo, 3).lerp(_key_color(hi, 3), t),
		"ground_bottom": _key_color(lo, 4).lerp(_key_color(hi, 4), t),
		"light_color": _key_color(lo, 5).lerp(_key_color(hi, 5), t),
		"light_energy": lerpf(float(lo[6]), float(hi[6]), t),
		"ambient_color": _key_color(lo, 7).lerp(_key_color(hi, 7), t),
		"ambient_energy": lerpf(float(lo[8]), float(hi[8]), t),
		"fog_color": _key_color(lo, 9).lerp(_key_color(hi, 9), t),
	}

# Everything the scene needs at a business time. `cloud` (0 to 1) greys the sky and dims the sun.
static func at(total_minutes: float, start_doy: int, cloud := 0.0) -> Dictionary:
	var doy := day_of_year(total_minutes, start_doy)
	var mod := fposmod(total_minutes, 1440.0)
	var el := elevation_deg(mod, doy)
	var az := azimuth_deg(mod, doy)
	var out := _lerp_keys(el)
	var night := 1.0 - smoothstep(-8.0, 4.0, el)
	if cloud > 0.0:
		var grey := OVERCAST * lerpf(1.0, 0.22, night)
		grey.a = 1.0
		var k := 0.72 * clampf(cloud, 0.0, 1.0)
		for key in ["sky_top", "sky_horizon", "ground_horizon", "fog_color"]:
			out[key] = (out[key] as Color).lerp(grey, k)
		out["light_energy"] = float(out["light_energy"]) * (1.0 - 0.6 * clampf(cloud, 0.0, 1.0))
		out["ambient_energy"] = float(out["ambient_energy"]) * (1.0 + 0.1 * cloud)
	# The light holds the low sun until the sky is nearly dark (so it does not swing round the moment the sun sets),
	# then rises smoothly to a weak "moon" high overhead that faintly lights the road. Same azimuth throughout, so
	# the direction only ever changes gradually.
	var w := smoothstep(-12.0, -2.0, el)
	var l := sun_vector(lerpf(50.0, maxf(el, 2.0), w), rad_to_deg(lerp_angle(deg_to_rad(MOON_AZ_DEG), deg_to_rad(az), w)))
	out["el"] = el
	out["az"] = az
	out["doy"] = doy
	out["night"] = night
	out["lamps"] = night > 0.45
	out["light_dir"] = -l                     # the way the light travels
	return out

static func clock_text(total_minutes: float) -> String:
	var m := int(floorf(total_minutes))
	return "%02d:%02d" % [(m % 1440) / 60, m % 60]
