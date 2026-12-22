extends RefCounted
# The distant backdrop of the road scene: three rows of hazy hills beyond the streamed terrain, shaped by the region of
# India (data/regions.json "hills"): granite domes, flat-topped mesas, dunes, forested ridges, plains or snow peaks. It
# follows the camera sideways, so the horizon stays full without loading any map cells. Pure scenery, one draw call, no
# collision. The clouds are in the photographed sky (core/sky_rig.gd).
# Caller: road.gd _environment() calls build(); refresh() calls follow() once a frame; the O key calls reshape().

const MeshKit = preload("res://core/mesh_kit.gd")

const HILL_R := 545.0                      # the furthest row; inside the camera's far plane (560 m)
const SEGMENTS := 240

# Rolling noise round the compass: sums of whole-number waves, so the ring closes.
static func _wave(a: float, freqs: Array, seed_: float) -> float:
	var h := 0.0
	var amp := 1.0
	var total := 0.0
	for f: float in freqs:
		h += amp * sin(f * a + seed_ * (f + 1.7))
		total += amp
		amp *= 0.62
	return h / total                         # -1..1

static func _bump(a: float, at: float, half: float) -> float:
	var d := absf(fposmod(a - at + PI, TAU) - PI) / half
	return maxf(1.0 - d * d, 0.0)

# The skyline at a compass angle, in metres above the road. row: 0 the furthest, 2 the nearest.
static func skyline(style: String, scale: float, a: float, row: int) -> float:
	var s := 3.1 * row + 0.7
	var h := 6.0
	match style:
		"granite":                               # rounded boulder hills standing alone on a flat plateau
			h = 7.0 + 5.0 * _wave(a, [3.0, 7.0, 16.0], s)
			for k in 7:
				var at := TAU * fposmod(0.618 * (k + 1) + 0.23 * row, 1.0)
				h = maxf(h, (20.0 + 36.0 * fposmod(0.377 * (k + row * 2 + 1), 1.0)) * sqrt(_bump(a, at, 0.07 + 0.09 * fposmod(0.71 * (k + 1), 1.0))) + 3.0 * _wave(a, [31.0, 53.0], s))
		"mesa":                                  # flat-topped trap hills with stepped sides
			var m := smoothstep(-0.05, 0.22, _wave(a, [2.0, 5.0, 9.0], s))
			h = 6.0 + 34.0 * (0.45 * smoothstep(0.1, 0.4, m) + 0.55 * smoothstep(0.6, 0.85, m)) + 2.0 * _wave(a, [23.0, 41.0], s)
		"dunes":
			h = 14.0 + 12.0 * absf(_wave(a, [5.0, 9.0, 14.0], s)) + 6.0 * _wave(a, [2.0, 3.0], s)
		"ridges":
			h = 24.0 + 16.0 * _wave(a, [2.0, 5.0, 11.0], s) + 6.0 * _wave(a, [19.0, 37.0], s + 2.0)
		"snow_peaks":
			var j := 1.0 - absf(_wave(a, [4.0, 9.0, 17.0, 31.0], s))
			h = 14.0 + 38.0 * pow(j, 2.2) + 8.0 * _wave(a, [2.0, 3.0], s)
		_:                                       # plains: a far tree line
			h = 14.0 + 5.0 * _wave(a, [21.0, 47.0, 83.0], s)
	return clampf(h * scale * (1.0 - 0.27 * row), 4.0, 190.0)

static func build(parent: Node3D, region := {}) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/hills.gdshader")
	var mi := MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = m
	root.add_child(mi)
	var h := {"root": root, "hills": mi, "hill_mat": m}
	reshape(h, region)
	return h

# Rebuilds the skyline for another region.
static func reshape(h: Dictionary, region: Dictionary) -> void:
	var hills: Dictionary = region.get("hills", {"style": "granite", "height": 1.0, "color": "8a8468", "top": "a39a80"})
	var haze := Color(String(region.get("haze", "d9d5c4")))
	var style := String(hills["style"])
	var scale := float(hills["height"])
	var low := Color(String(hills["color"]))
	var high := Color(String(hills["top"]))
	var snow := style == "snow_peaks"
	var kit := MeshKit.new()
	var steps := [0.0, 0.3, 0.55, 0.8, 1.0]
	for row in 3:
		var r := HILL_R - 11.0 * row
		var clear := 0.24 + 0.17 * row           # how much of the hill's own colour gets through the air
		var base := kit.v.size()
		for i in SEGMENTS + 1:
			var a := TAU * i / SEGMENTS
			var h0 := skyline(style, scale, a, row)
			var slope := (skyline(style, scale, a + 0.012, row) - skyline(style, scale, a - 0.012, row)) / (HILL_R * 0.024)
			var inward := Vector3(-sin(a), 0.0, cos(a))
			for q in steps.size():
				var f: float = steps[q]
				var gully := _wave(a, [29.0, 61.0, 97.0], 1.3 + 2.0 * f + row) * (1.0 - 0.5 * f)
				var lit := 1.0 + clampf(slope * 0.45, -0.22, 0.22) + 0.10 * gully
				var col := low.lerp(high, f * 0.7)
				if snow:
					col = low.lerp(high, smoothstep(13.0, 24.0, h0 * f / scale + 5.0 * gully))
				col = Color(col.r * lit, col.g * lit, col.b * lit)
				var c := haze.lerp(col, clear * (0.35 + 0.65 * f) * (1.35 if snow else 1.0))
				kit._vert(Vector3(sin(a) * r, -40.0 if q == 0 else h0 * f, -cos(a) * r), inward, c)
		var m := steps.size()
		for i in SEGMENTS:
			for q in m - 1:
				var p := base + i * m + q
				kit.i.append_array([p, p + 1, p + m + 1, p, p + m + 1, p + m])
	(h["hills"] as MeshInstance3D).mesh = kit.to_mesh(null)

# Tints the hills for the time of day (white keeps the daytime colours, darker blues are night) and hides them behind mist
# or rain: veil 0 is clear air, 1 hides them completely.
static func set_tint(h: Dictionary, hills: Color, veil := 0.0) -> void:
	var c := hills.srgb_to_linear()
	var m: ShaderMaterial = h["hill_mat"]
	m.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
	m.set_shader_parameter("veil", veil)

# Keeps the backdrop centred on the camera.
static func follow(h: Dictionary, cam_pos: Vector3, ground_y: float, _dt: float) -> void:
	(h["root"] as Node3D).position = Vector3(cam_pos.x, ground_y, cam_pos.z)
