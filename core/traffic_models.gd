extends RefCounted
# Bodies for the ambient traffic (cars, SUVs, motorcycles, auto-rickshaws, buses, trucks, tractors, vans): original, unbranded
# shapes with curved panels, glass, wheels and lamps, built with MeshKit and drawn with the shared material of core/look.gd.
# Each model is two meshes: the body, and the glowing lamps, which are switched on at night and in rain.
# Frame: the vehicle's centre on the ground, forward is -z, width along x, up is +y. Sizes follow data/traffic.json.
# Caller: core/traffic_view.gd asks for build(kind, variant); results are cached, so each kind and colour is built once.

const MeshKit = preload("res://core/mesh_kit.gd")
const Look = preload("res://core/look.gd")

static var _cache := {}

const GLASS := Color("1c2629")
const TYRE := Color("1d1d1e")
const RIM := Color("b9bdc0")
const TRIM := Color("2a2b2d")
const LAMP_FRONT := Color("fff3d0")
const LAMP_REAR := Color("ff2a1c")
const CAR_COLOURS := ["e4e4e0", "a9adb0", "8c1d1a", "1f3a5c", "3c3e41", "c9c2b0"]
const BUS_LIVERIES := [["a3271f", "e6dfcc"], ["1f4a70", "e2ddcc"], ["2b6a45", "e6dfcc"], ["b8701c", "e6dfcc"], ["57326b", "ded8ca"], ["7d2320", "c9c9c5"]]
const TRUCK_COLOURS := ["b98414", "1f5283", "9c261d", "28603c", "c9c7be", "b8541c"]
const SHIRTS := ["9c2a22", "2a456a", "d6d3c8", "35684a", "b88a24", "5b3b6e"]

# {"body": ArrayMesh, "lamps": ArrayMesh, "tris": int} for a kind and colour variant (0..5).
static func build(kind: String, variant: int) -> Dictionary:
	var v := variant % 6
	var key := "%s|%d" % [kind, v]
	if _cache.has(key):
		return _cache[key]
	var k := MeshKit.new()
	var lk := MeshKit.new()
	lk.kind = MeshKit.M_LAMP
	match kind:
		"car":
			_car(k, lk, 4.2, 1.75, 1.48, Color(CAR_COLOURS[v]), v % 2 == 1, false)
		"suv":
			_car(k, lk, 4.7, 1.85, 1.78, Color(CAR_COLOURS[(v + 2) % 6]), false, true)
		"van":
			_van(k, lk, 5.2, 1.9, Color(CAR_COLOURS[v % 2]))
		"bike":
			_bike(k, lk, Color(SHIRTS[v]), Color(CAR_COLOURS[(v + 3) % 6]))
		"auto":
			_auto(k, lk, v)
		"bus":
			_bus(k, lk, 11.0, 2.5, BUS_LIVERIES[v])
		"truck":
			_truck(k, lk, 8.6, 2.5, v)
		"tractor":
			_tractor(k, lk, v)
		_:
			k.box(Vector3(0, 0.8, 0), Vector3(1.8, 1.2, 4.0), Color("888888"))
	var out := {"body": k.to_mesh(Look.solid()), "lamps": lk.to_mesh(_lamp_material()), "tris": k.triangles() + lk.triangles()}
	_cache[key] = out
	return out

# Builds every kind and colour now, so that no frame of the drive has to wait for one.
static func warm() -> void:
	for kind: String in ["car", "suv", "van", "bike", "auto", "bus", "truck", "tractor"]:
		for v in 6:
			build(kind, v)

static func _lamp_material() -> StandardMaterial3D:
	var m := MeshKit.material(1.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

# ---------------------------------------------------------------- shared parts
# A tyre with a rounded shoulder and a pressed steel rim, on the x axis. `x` is the outer face; the wheel goes inwards.
static func _wheel(k: MeshKit, x: float, z: float, r: float, w: float, rim := RIM) -> void:
	var s := signf(x) if x != 0.0 else 1.0
	var mid := x - s * w * 0.5
	k.kind = MeshKit.M_RUBBER
	k.lathe(Vector3(mid, r, z), PackedVector2Array([Vector2(r * 0.62, -w * 0.5), Vector2(r * 0.94, -w * 0.5), Vector2(r, -w * 0.32), Vector2(r, w * 0.32), Vector2(r * 0.94, w * 0.5), Vector2(r * 0.62, w * 0.5)]), 14, TYRE, 0)
	k.kind = MeshKit.M_STEEL
	var face := x + s * 0.004
	var disc := PackedVector2Array([Vector2(r * 0.64, 0.0), Vector2(r * 0.56, -0.012), Vector2(r * 0.30, -0.004), Vector2(r * 0.20, 0.016), Vector2(0.0, 0.018)])
	for j in disc.size():
		disc[j].y *= s
	if s < 0.0:
		disc.reverse()                     # a lathe's outside depends on the order of its profile
	k.lathe(Vector3(face, r, z), disc, 12, rim, 0)
	if x == 0.0:
		k.cylinder(Vector3(0, r, z), r * 0.6, w * 0.8, 12, rim, 0, true)

# The dark hollow of a wheel arch, just proud of the body side.
static func _arch(k: MeshKit, x: float, z: float, r: float) -> void:
	k.kind = MeshKit.M_RUBBER
	k.cylinder(Vector3(x, r * 1.17, z), r * 1.15, 0.010, 16, Color("101112"), 0, true)

# One slice across a car body: rounded sills, bulging sides, shoulders drawn in to `top` of the width, a slightly domed lid.
static func _slice(z: float, w: float, y0: float, y1: float, top := 0.9, crown := 0.03) -> Array:
	var h := y1 - y0
	var half := [Vector2(0.80, y0), Vector2(0.96, y0 + h * 0.10), Vector2(1.0, y0 + h * 0.42), Vector2(0.985, y0 + h * 0.74), Vector2(lerpf(top, 0.985, 0.45), y1 - h * 0.05), Vector2(top * 0.86, y1), Vector2(top * 0.42, y1 + crown)]
	var ring: Array = []
	for q: Vector2 in half:
		ring.append(Vector3(q.x * w * 0.5, q.y, z))
	for j in range(half.size() - 1, -1, -1):
		ring.append(Vector3(-half[j].x * w * 0.5, half[j].y, z))
	return ring

static func _cap(k: MeshKit, ring: Array, out: Vector3, col: Color) -> void:
	k.panel(PackedVector3Array(ring), out, col)

static func _strip(k: MeshKit, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	k.tube(PackedVector3Array([a, b]), r, 5, col)

# Head and tail lamps: a glass on the body, and the glow that is switched on after dark.
static func _lamp(k: MeshKit, lk: MeshKit, p: Vector3, s: Vector2, front: bool) -> void:
	var out := -1.0 if front else 1.0
	k.kind = MeshKit.M_CHROME if front else MeshKit.M_PAINT
	k.bevel_box(p, Vector3(s.x, s.y, 0.06), 0.02, Color("dfe4e6") if front else Color("8f1712"))
	lk.quad(p + Vector3(-s.x, -s.y, 0) * 0.42 + Vector3(0, 0, out * 0.034), p + Vector3(s.x, -s.y, 0) * 0.42 + Vector3(0, 0, out * 0.034), p + Vector3(s.x, s.y, 0) * 0.42 + Vector3(0, 0, out * 0.034), p + Vector3(-s.x, s.y, 0) * 0.42 + Vector3(0, 0, out * 0.034), Vector3(0, 0, out), LAMP_FRONT if front else LAMP_REAR)

static func _plate(k: MeshKit, y: float, z: float, front: bool) -> void:
	k.kind = MeshKit.M_PLASTER
	k.box(Vector3(0, y, z), Vector3(0.46, 0.11, 0.02), Color("e8e6dc") if front else Color("dcb92e"))

# ---------------------------------------------------------------- cars and SUVs
static func _car(k: MeshKit, lk: MeshKit, l: float, w: float, h: float, col: Color, boot: bool, tall: bool) -> void:
	var u := l * 0.5
	var y0 := 0.30 if tall else 0.20
	var belt := h * 0.60
	var nose := h * (0.52 if tall else 0.47)
	var tail := belt + 0.02 if not boot else h * 0.63
	var body: Array = []
	for s: Array in [[-1.0, 0.72, y0 + 0.14, nose - 0.16, 0.86], [-0.985, 0.88, y0 + 0.04, nose - 0.07, 0.86], [-0.93, 0.95, y0, nose - 0.01, 0.88], [-0.78, 0.985, y0, nose + 0.03, 0.88], [-0.46, 1.0, y0, belt - 0.03, 0.88], [-0.20, 1.0, y0, belt, 0.90], [0.35, 1.0, y0, belt + 0.01, 0.90], [0.80, 0.985, y0, tail, 0.88], [0.94, 0.95, y0, tail - 0.02, 0.86], [0.985, 0.88, y0 + 0.05, tail - 0.09, 0.84], [1.0, 0.76, y0 + 0.16, tail - 0.20, 0.82]]:
		body.append(_slice(float(s[0]) * u, float(s[1]) * w, float(s[2]), float(s[3]), float(s[4])))
	k.kind = MeshKit.M_PAINT
	k.loft(body, col)
	_cap(k, body[0], Vector3.FORWARD, col)
	_cap(k, body[body.size() - 1], Vector3.BACK, col)
	# the glasshouse: windscreen, roof, back glass
	var rear := 0.90 if not boot else 0.66
	var top: Array = [[-0.46, belt - 0.06, 0.88], [-0.40, belt + (h - belt) * 0.22, 0.87], [-0.13, h - 0.07, 0.80], [0.05, h - 0.01, 0.77], [0.30, h, 0.76], [rear - 0.28, h - 0.03, 0.75], [rear - 0.12, h - 0.10, 0.75], [rear, belt + 0.05, 0.84]]
	var glass: Array = []
	var roof: Array = []
	for s: Array in top:
		var z := float(s[0]) * u
		var y := float(s[1])
		var hw := float(s[2]) * w * 0.5
		var base := belt - 0.08
		var lean := clampf((y - base) / (h - base), 0.0, 1.0)
		var out := lerpf(hw, 0.45 * w, 1.0 - lean)
		var ring: Array = [Vector3(0.45 * w, base, z), Vector3(out * 1.02, lerpf(base, y, 0.55), z), Vector3(out, y - 0.05 * lean, z), Vector3(out * 0.86, y, z), Vector3(out * 0.4, y + 0.02 * lean, z)]
		for j in range(4, -1, -1):
			ring.append(Vector3(-ring[j].x, ring[j].y, z))
		glass.append(ring)
	k.kind = MeshKit.M_GLASS
	k.loft(glass, GLASS, true)
	k.kind = MeshKit.M_PAINT
	for j in range(2, 7):
		var ring: Array = []
		for q in range(2, 8):
			ring.append((glass[j][q] as Vector3) + Vector3(0, 0.014, 0) + Vector3(signf((glass[j][q] as Vector3).x) * 0.012 if q == 2 or q == 7 else 0.0, 0, 0))
		roof.append(ring)
	k.loft(roof, col, true)
	for s: float in [-1.0, 1.0]:                                          # pillars: front, middle, rear
		var side := 2 if s > 0.0 else 7
		_strip(k, (glass[0][1 if s > 0.0 else 8] as Vector3) + Vector3(s * 0.0, 0.0, 0.0), glass[2][side], 0.035, col)
		var m0 := Vector3(s * 0.455 * w, belt - 0.02, 0.12 * u)
		_strip(k, m0, Vector3(s * 0.385 * w, h - 0.06, 0.16 * u), 0.03, TRIM)
		_strip(k, glass[6][side], (glass[7][1 if s > 0.0 else 8] as Vector3), 0.05, col)
		if tall:
			_strip(k, Vector3(s * 0.455 * w, belt - 0.02, 0.52 * u), Vector3(s * 0.385 * w, h - 0.05, 0.52 * u), 0.04, col)
			k.kind = MeshKit.M_STEEL
			_strip(k, Vector3(s * 0.34 * w, h + 0.05, -0.05 * u), Vector3(s * 0.34 * w, h + 0.05, 0.6 * u), 0.018, RIM)
			k.kind = MeshKit.M_PAINT
		k.kind = MeshKit.M_RUBBER                                          # door gaps, sill, handle, mirror
		for z: float in [-0.30, 0.14, 0.55]:
			k.box(Vector3(s * (w * 0.5 - 0.004), (y0 + belt) * 0.5 + 0.03, z * u), Vector3(0.012, (belt - y0) * 0.72, 0.012), Color("0f1011"))
		k.bevel_box(Vector3(s * (w * 0.49), y0 + 0.05, 0.0), Vector3(0.06, 0.10, l * 0.44), 0.02, TRIM)
		k.kind = MeshKit.M_PAINT
		k.bevel_box(Vector3(s * (w * 0.5 + 0.08), belt + 0.06, -0.34 * u), Vector3(0.17, 0.12, 0.09), 0.03, col)
		k.kind = MeshKit.M_CHROME
		for z: float in [0.04, 0.46]:
			k.box(Vector3(s * (w * 0.5 + 0.004), belt - 0.11, z * u), Vector3(0.02, 0.022, 0.14), RIM)
		_lamp(k, lk, Vector3(s * w * 0.345, nose - 0.13, -u * 0.985), Vector2(0.34, 0.13), true)
		_lamp(k, lk, Vector3(s * w * 0.37, tail - 0.18, u * 0.985), Vector2(0.24, 0.20), false)
		var r := 0.36 if tall else 0.31
		for z: float in [-0.61, 0.60]:
			_arch(k, s * (w * 0.5 - 0.004), z * u, r)
			_wheel(k, s * (w * 0.5 + 0.018), z * u, r, 0.2)
	k.kind = MeshKit.M_RUBBER
	k.bevel_box(Vector3(0, nose - 0.14, -u * 1.0), Vector3(w * 0.42, 0.12, 0.05), 0.02, Color("141516"))                  # grille and bumpers
	k.bevel_box(Vector3(0, y0 + 0.12, -u * 0.985), Vector3(w * 0.80, 0.15, 0.10), 0.03, TRIM)
	k.bevel_box(Vector3(0, y0 + 0.14, u * 0.985), Vector3(w * 0.80, 0.17, 0.10), 0.03, TRIM)
	_plate(k, y0 + 0.16, -u - 0.03, true)
	_plate(k, tail - 0.30, u + 0.012, true)
	k.shade_below(0.15, 0.75, 0.55)

# ---------------------------------------------------------------- goods and people carrier
static func _van(k: MeshKit, lk: MeshKit, l: float, w: float, col: Color) -> void:
	var u := l * 0.5
	var body: Array = []
	for s: Array in [[-1.0, 0.80, 0.42, 0.78, 0.86], [-0.98, 0.92, 0.30, 0.94, 0.86], [-0.90, 0.98, 0.28, 1.04, 0.86], [-0.72, 1.0, 0.28, 1.22, 0.86], [-0.46, 1.0, 0.28, 1.88, 0.80], [-0.30, 1.0, 0.28, 1.98, 0.82], [0.92, 1.0, 0.28, 1.98, 0.82], [0.985, 0.96, 0.32, 1.92, 0.80], [1.0, 0.90, 0.40, 1.80, 0.80]]:
		body.append(_slice(float(s[0]) * u, float(s[1]) * w, float(s[2]), float(s[3]), float(s[4])))
	k.kind = MeshKit.M_PAINT
	k.loft(body, col)
	_cap(k, body[0], Vector3.FORWARD, TRIM)
	_cap(k, body[body.size() - 1], Vector3.BACK, col)
	k.kind = MeshKit.M_GLASS
	k.quad(Vector3(-w * 0.41, 1.25, -0.725 * u), Vector3(w * 0.41, 1.25, -0.725 * u), Vector3(w * 0.36, 1.84, -0.49 * u), Vector3(-w * 0.36, 1.84, -0.49 * u), Vector3(0, 0.6, -0.8), GLASS)
	for s: float in [-1.0, 1.0]:
		for z: Array in [[-0.56, -0.16], [-0.12, 0.38], [0.42, 0.90]]:
			k.quad(Vector3(s * w * 0.501, 1.26, float(z[0]) * u), Vector3(s * w * 0.501, 1.26, float(z[1]) * u), Vector3(s * w * 0.468, 1.76, float(z[1]) * u), Vector3(s * w * 0.468, 1.76, maxf(float(z[0]), -0.44) * u), Vector3(s, 0.05, 0), GLASS)
		_lamp(k, lk, Vector3(s * w * 0.37, 0.80, -u * 0.98), Vector2(0.28, 0.20), true)
		_lamp(k, lk, Vector3(s * w * 0.42, 1.05, u * 0.995), Vector2(0.14, 0.40), false)
		for z: float in [-0.62, 0.60]:
			_arch(k, s * (w * 0.5 - 0.004), z * u, 0.33)
			_wheel(k, s * (w * 0.5 + 0.018), z * u, 0.33, 0.21)
		k.kind = MeshKit.M_PAINT
		k.bevel_box(Vector3(s * (w * 0.5 + 0.10), 1.32, -0.60 * u), Vector3(0.16, 0.24, 0.08), 0.03, TRIM)
	k.kind = MeshKit.M_GLASS
	k.quad(Vector3(-w * 0.36, 1.25, u * 1.002), Vector3(w * 0.36, 1.25, u * 1.002), Vector3(w * 0.33, 1.72, u * 1.002), Vector3(-w * 0.33, 1.72, u * 1.002), Vector3.BACK, GLASS)
	k.kind = MeshKit.M_RUBBER
	k.bevel_box(Vector3(0, 0.42, -u), Vector3(w * 0.90, 0.20, 0.12), 0.04, TRIM)
	k.bevel_box(Vector3(0, 0.42, u), Vector3(w * 0.90, 0.20, 0.12), 0.04, TRIM)
	_plate(k, 0.44, -u - 0.07, true)
	k.shade_below(0.2, 0.9, 0.55)

# ---------------------------------------------------------------- motorcycle and rider
static func _bike(k: MeshKit, lk: MeshKit, shirt: Color, paint: Color, rider := true) -> void:
	for z: float in [-0.68, 0.66]:
		k.kind = MeshKit.M_RUBBER
		k.lathe(Vector3(0, 0.31, z), PackedVector2Array([Vector2(0.245, -0.045), Vector2(0.295, -0.04), Vector2(0.31, 0.0), Vector2(0.295, 0.04), Vector2(0.245, 0.045), Vector2(0.245, -0.045)]), 16, TYRE, 0)
		k.kind = MeshKit.M_STEEL
		k.lathe(Vector3(0, 0.31, z), PackedVector2Array([Vector2(0.0, -0.05), Vector2(0.06, -0.05), Vector2(0.06, 0.05), Vector2(0.0, 0.05)]), 8, RIM, 0)
		for j in 5:
			var a := TAU * j / 5.0
			_strip(k, Vector3(0, 0.31, z), Vector3(0, 0.31 + sin(a) * 0.25, z + cos(a) * 0.25), 0.014, RIM)
	for x: float in [-0.06, 0.06]:
		_strip(k, Vector3(x, 0.31, -0.68), Vector3(x, 0.98, -0.43), 0.02, RIM)
		_strip(k, Vector3(x * 1.4, 0.31, 0.66), Vector3(x * 1.4, 0.70, 0.34), 0.018, TRIM)
	k.bevel_box(Vector3(0, 0.42, -0.02), Vector3(0.24, 0.28, 0.36), 0.05, Color("55585b"))                                # engine
	_strip(k, Vector3(0.13, 0.30, -0.10), Vector3(0.15, 0.36, 0.80), 0.035, RIM)
	k.kind = MeshKit.M_PAINT
	var tank: Array = []
	for s: Array in [[-0.42, 0.05, 0.80, 0.86], [-0.34, 0.20, 0.72, 0.94], [-0.16, 0.26, 0.70, 0.96], [0.04, 0.18, 0.70, 0.86], [0.10, 0.10, 0.72, 0.80]]:
		tank.append(_slice(float(s[0]), float(s[1]), float(s[2]), float(s[3]), 0.8, 0.01))
	k.loft(tank, paint)
	k.bevel_box(Vector3(0, 0.66, 0.42), Vector3(0.18, 0.14, 0.50), 0.05, paint)
	k.arc_band(0.66, 0.31, 0.33, 0.35, -0.06, 0.06, 20.0, 150.0, 6, paint)
	k.arc_band(-0.68, 0.31, 0.33, 0.35, -0.05, 0.05, 40.0, 150.0, 6, paint)
	k.kind = MeshKit.M_RUBBER
	k.bevel_box(Vector3(0, 0.78, 0.36), Vector3(0.26, 0.09, 0.66), 0.04, Color("1a1a1b"))
	_strip(k, Vector3(-0.34, 1.02, -0.36), Vector3(0.34, 1.02, -0.36), 0.016, TRIM)
	if rider:
		_person(k, Vector3(0, 0.82, 0.22), shirt, true)
	else:                                                # on its side stand
		_strip(k, Vector3(-0.10, 0.32, 0.10), Vector3(-0.27, 0.02, 0.18), 0.016, TRIM)
	_lamp(k, lk, Vector3(0, 0.90, -0.52), Vector2(0.17, 0.17), true)
	_lamp(k, lk, Vector3(0, 0.70, 0.70), Vector2(0.14, 0.08), false)

# A seated rider or driver: hips at `at`, hands reaching forward.
static func _person(k: MeshKit, at: Vector3, shirt: Color, helmet: bool) -> void:
	var skin := Color("6e4a34")
	k.kind = MeshKit.M_PLASTER
	var body: Array = []
	for s: Array in [[0.0, 0.17, 0.12, 0.0], [0.18, 0.16, 0.11, -0.02], [0.40, 0.20, 0.115, -0.07], [0.50, 0.17, 0.09, -0.09], [0.56, 0.06, 0.06, -0.09]]:
		var ring: Array = []
		for j in 10:
			var a := TAU * j / 10.0
			ring.append(at + Vector3(cos(a) * float(s[1]), float(s[0]), sin(a) * float(s[2]) + float(s[3])))
		body.append(ring)
	k.loft(body, shirt)
	for s: float in [-1.0, 1.0]:
		k.tube(PackedVector3Array([at + Vector3(s * 0.19, 0.45, -0.08), at + Vector3(s * 0.27, 0.24, -0.26)]), 0.045, 6, shirt)
		k.tube(PackedVector3Array([at + Vector3(s * 0.27, 0.24, -0.26), at + Vector3(s * 0.28, 0.20, -0.55)]), 0.034, 6, skin)
		k.tube(PackedVector3Array([at + Vector3(s * 0.10, 0.02, 0.0), at + Vector3(s * 0.19, 0.02, -0.38), at + Vector3(s * 0.16, -0.40, -0.26)]), 0.065, 6, Color("2b3038"))
	k.kind = MeshKit.M_PAINT if helmet else MeshKit.M_PLASTER
	k.lathe(at + Vector3(0, 0.72, -0.10), PackedVector2Array([Vector2(0.06, -0.15), Vector2(0.115, -0.09), Vector2(0.13, 0.0), Vector2(0.10, 0.09), Vector2(0.0, 0.135)]), 10, Color("c9c7c0") if helmet else skin, 1)
	if helmet:
		k.kind = MeshKit.M_GLASS
		k.quad(at + Vector3(-0.08, 0.68, -0.232), at + Vector3(0.08, 0.68, -0.232), at + Vector3(0.08, 0.76, -0.225), at + Vector3(-0.08, 0.76, -0.225), Vector3.FORWARD, GLASS)

# ---------------------------------------------------------------- three-wheeler
static func _auto(k: MeshKit, lk: MeshKit, v: int) -> void:
	var lower := Color("c79a17") if v % 2 == 0 else Color("23603c")
	var hood := Color("1b1c1d") if v % 3 != 0 else Color("c79a17")
	k.kind = MeshKit.M_PAINT
	var nose: Array = []
	for s: Array in [[-1.30, 0.30, 0.52, 0.74], [-1.24, 0.52, 0.40, 0.94], [-1.10, 0.76, 0.34, 1.02], [-0.92, 1.02, 0.30, 1.04], [-0.78, 1.16, 0.28, 1.02]]:
		nose.append(_slice(float(s[0]), float(s[1]), float(s[2]), float(s[3]), 0.9, 0.0))
	k.loft(nose, lower)
	_cap(k, nose[0], Vector3.FORWARD, lower)
	k.bevel_box(Vector3(0, 0.36, 0.0), Vector3(1.22, 0.12, 1.7), 0.04, lower.darkened(0.3))                                # floor
	k.bevel_box(Vector3(0, 0.66, 0.92), Vector3(1.30, 0.66, 0.66), 0.10, lower)                                            # rear body
	k.kind = MeshKit.M_PLASTER                                                                                             # canvas hood
	var top: Array = []
	for s: Array in [[-0.62, 1.64, 0.50], [-0.40, 1.74, 0.56], [0.50, 1.76, 0.60], [1.00, 1.66, 0.60], [1.20, 1.36, 0.58], [1.26, 0.98, 0.56]]:
		var ring: Array = []
		for j in 7:
			var x := lerpf(1.0, -1.0, j / 6.0)
			ring.append(Vector3(x * float(s[2]), float(s[1]) - 0.10 * pow(absf(x), 4.0), float(s[0])))
		top.append(ring)
	k.loft(top, hood, true)
	for s: float in [-1.0, 1.0]:
		k.quad(Vector3(s * 0.60, 0.98, 0.72), Vector3(s * 0.60, 0.98, 1.22), Vector3(s * 0.595, 1.58, 1.02), Vector3(s * 0.595, 1.66, 0.72), Vector3(s, 0, 0), hood)
	k.kind = MeshKit.M_GLASS
	k.quad(Vector3(-0.52, 1.02, -0.86), Vector3(0.52, 1.02, -0.86), Vector3(0.48, 1.62, -0.64), Vector3(-0.48, 1.62, -0.64), Vector3(0, 0.35, -0.9), GLASS.lightened(0.12))
	k.kind = MeshKit.M_STEEL
	for s: float in [-1.0, 1.0]:
		_strip(k, Vector3(s * 0.55, 1.0, -0.84), Vector3(s * 0.51, 1.66, -0.62), 0.022, TRIM)
		_strip(k, Vector3(s * 0.59, 0.42, 0.02), Vector3(s * 0.57, 1.68, 0.02), 0.020, TRIM)
		_arch(k, s * 0.652, 0.86, 0.22)
		_wheel(k, s * 0.665, 0.86, 0.22, 0.12)
		_lamp(k, lk, Vector3(s * 0.52, 0.70, 1.25), Vector2(0.12, 0.16), false)
	k.kind = MeshKit.M_RUBBER
	k.bevel_box(Vector3(0, 0.62, 0.42), Vector3(1.12, 0.14, 0.44), 0.05, Color("3a1f1c"))                                  # passenger bench
	k.bevel_box(Vector3(0, 0.95, 0.66), Vector3(1.12, 0.55, 0.12), 0.05, Color("3a1f1c"))
	_person(k, Vector3(0, 0.66, -0.12), Color("a08a5c"), false)
	_wheel(k, 0.0, -1.05, 0.22, 0.12)
	_lamp(k, lk, Vector3(0, 0.80, -1.28), Vector2(0.20, 0.20), true)
	_plate(k, 0.52, 1.265, false)

# ---------------------------------------------------------------- bus
static func _bus(k: MeshKit, lk: MeshKit, l: float, w: float, livery: Array) -> void:
	var u := l * 0.5
	var lower := Color(String(livery[0]))
	var upper := Color(String(livery[1]))
	k.kind = MeshKit.M_PAINT
	for part: Array in [[lower, 0.42, 1.52, 0], [upper, 1.52, 2.98, 1]]:                                                     # two-tone shell
		var rings: Array = []
		for s: Array in [[-1.0, 0.84, 0.0], [-0.992, 0.95, 0.0], [-0.965, 1.0, 0.0], [0.97, 1.0, 0.0], [0.992, 0.96, 0.0], [1.0, 0.88, 0.0]]:
			var hw := float(s[1]) * w * 0.5
			var z := float(s[0]) * u + (0.0 if int(part[3]) == 0 or float(s[0]) > 0.0 else 0.10)
			var y0 := float(part[1])
			var y1 := float(part[2])
			var side: Array = [Vector2(hw, y0), Vector2(hw, y1)] if int(part[3]) == 0 else [Vector2(hw, y0), Vector2(hw * 0.985, y1 - 0.30), Vector2(hw * 0.93, y1 - 0.10), Vector2(hw * 0.70, y1), Vector2(0.0, y1 + 0.03)]
			var ring: Array = []
			for q: Vector2 in side:
				ring.append(Vector3(q.x, q.y, z))
			for j in range(side.size() - 1, -1, -1):
				ring.append(Vector3(-side[j].x, side[j].y, z))
			rings.append(ring)
		k.loft(rings, part[0], true)
		_cap(k, rings[0], Vector3.FORWARD, part[0])
		_cap(k, rings[rings.size() - 1], Vector3.BACK, part[0])
	for s: float in [-1.0, 1.0]:
		k.kind = MeshKit.M_GLASS
		for j in 7:
			var z0 := -u + 1.65 + 1.28 * j
			if s < 0.0 and j == 0:
				z0 += 0.0
			k.quad(Vector3(s * (w * 0.5 + 0.006), 1.62, z0), Vector3(s * (w * 0.5 + 0.006), 1.62, z0 + 1.16), Vector3(s * (w * 0.4925 + 0.006), 2.42, z0 + 1.16), Vector3(s * (w * 0.4925 + 0.006), 2.42, z0), Vector3(s, 0, 0), GLASS)
		k.quad(Vector3(s * (w * 0.5 + 0.004), 1.45, -u + 0.42), Vector3(s * (w * 0.5 + 0.004), 1.45, -u + 1.45), Vector3(s * (w * 0.4925 + 0.004), 2.42, -u + 1.45), Vector3(s * (w * 0.4925 + 0.004), 2.42, -u + 0.48), Vector3(s, 0, 0), GLASS)
		k.kind = MeshKit.M_STEEL
		_strip(k, Vector3(s * (w * 0.5 + 0.012), 2.02, -u + 1.6), Vector3(s * (w * 0.5 + 0.012), 2.02, u - 0.6), 0.012, RIM)       # window bar
		k.kind = MeshKit.M_PAINT
		k.box(Vector3(s * (w * 0.5 + 0.004), 1.10, 0.1), Vector3(0.012, 0.16, l * 0.90), upper)                              # waist stripe
		k.box(Vector3(s * (w * 0.5 + 0.004), 0.90, 0.1), Vector3(0.012, 0.05, l * 0.90), upper)
		k.kind = MeshKit.M_RUBBER
		k.tube(PackedVector3Array([Vector3(s * w * 0.46, 2.5, -u + 0.05), Vector3(s * (w * 0.5 + 0.16), 2.42, -u - 0.18)]), 0.018, 5, TRIM)
		k.bevel_box(Vector3(s * (w * 0.5 + 0.18), 2.16, -u - 0.18), Vector3(0.20, 0.42, 0.08), 0.03, TRIM)
		_lamp(k, lk, Vector3(s * w * 0.37, 0.92, -u - 0.005), Vector2(0.30, 0.26), true)
		_lamp(k, lk, Vector3(s * w * 0.41, 1.10, u + 0.005), Vector2(0.18, 0.42), false)
		for z: float in [-u + 2.3, u - 2.7]:
			_arch(k, s * (w * 0.5 + 0.001), z, 0.50)
			_wheel(k, s * (w * 0.5 + 0.02), z, 0.50, 0.30, Color("8f9396"))
	k.kind = MeshKit.M_GLASS
	k.quad(Vector3(-w * 0.44, 1.46, -u - 0.012), Vector3(w * 0.44, 1.46, -u - 0.012), Vector3(w * 0.42, 2.50, -u + 0.085), Vector3(-w * 0.42, 2.50, -u + 0.085), Vector3(0, 0.1, -1), GLASS)
	k.quad(Vector3(-w * 0.36, 1.75, u + 0.008), Vector3(w * 0.36, 1.75, u + 0.008), Vector3(w * 0.36, 2.42, u + 0.008), Vector3(-w * 0.36, 2.42, u + 0.008), Vector3.BACK, GLASS)
	k.kind = MeshKit.M_RUBBER
	k.box(Vector3(0, 2.0, -u + 0.03), Vector3(0.04, 1.0, 0.05), TRIM)
	k.bevel_box(Vector3(0, 2.70, -u + 0.07), Vector3(w * 0.66, 0.24, 0.06), 0.02, Color("15171a"))                          # route board
	k.bevel_box(Vector3(0, 0.54, -u - 0.03), Vector3(w * 0.96, 0.30, 0.16), 0.05, TRIM)
	k.bevel_box(Vector3(0, 0.54, u + 0.03), Vector3(w * 0.96, 0.30, 0.16), 0.05, TRIM)
	k.bevel_box(Vector3(0, 1.04, -u - 0.01), Vector3(w * 0.42, 0.34, 0.04), 0.02, Color("17181a"))
	k.kind = MeshKit.M_SIGN
	k.box(Vector3(0, 2.70, -u + 0.035), Vector3(w * 0.56, 0.13, 0.01), Color("d9871c"))
	k.kind = MeshKit.M_STEEL                                                                                                 # roof rack with luggage under a sheet
	for s: float in [-1.0, 1.0]:
		_strip(k, Vector3(s * 0.85, 3.26, -1.2), Vector3(s * 0.85, 3.26, 3.6), 0.02, RIM)
		for j in 5:
			_strip(k, Vector3(s * 0.85, 2.96, -1.2 + 1.2 * j), Vector3(s * 0.85, 3.26, -1.2 + 1.2 * j), 0.016, RIM)
	k.kind = MeshKit.M_PLASTER
	k.blob(Vector3(0, 3.02, 1.0), Vector3(0.78, 0.34, 1.7), 10, 6, Color("3f5a66"), 3, 0.10)
	k.blob(Vector3(0.1, 3.02, 2.8), Vector3(0.62, 0.28, 0.7), 8, 5, Color("7a5236"), 5, 0.12)
	_plate(k, 0.56, -u - 0.12, false)
	k.shade_below(0.3, 1.3, 0.6)

# ---------------------------------------------------------------- goods truck
static func _truck(k: MeshKit, lk: MeshKit, l: float, w: float, v: int) -> void:
	var u := l * 0.5
	var cab := Color(TRUCK_COLOURS[v])
	var body := Color(TRUCK_COLOURS[(v + 1) % 6])
	k.kind = MeshKit.M_STEEL
	for s: float in [-1.0, 1.0]:                                                                                          # chassis rails, tank, side guard
		k.box(Vector3(s * 0.42, 0.78, 0.2), Vector3(0.12, 0.24, l - 0.6), Color("2b2c2e"))
	k.lathe(Vector3(w * 0.36, 0.72, 0.1), PackedVector2Array([Vector2(0.0, -0.5), Vector2(0.27, -0.48), Vector2(0.27, 0.48), Vector2(0.0, 0.5)]), 14, Color("a9adb0"), 2)
	k.bevel_box(Vector3(-w * 0.36, 0.72, 0.0), Vector3(0.5, 0.42, 0.8), 0.04, Color("38393b"))
	k.kind = MeshKit.M_PAINT                                                                                               # cab: a rounded shell, raked at the front
	var z1 := -u + 1.85
	var rings: Array = []
	for s: Array in [[0.0, 0.86, 0.10], [0.03, 0.96, 0.04], [0.12, 1.0, 0.0], [0.94, 1.0, 0.0], [1.0, 0.97, 0.02]]:
		var hw := float(s[1]) * w * 0.49
		var t := float(s[0])
		var ring: Array = []
		for q: Array in [[1.0, 0.72], [1.0, 1.75], [0.975, 2.55], [0.93, 2.84], [0.78, 2.97], [0.0, 3.0]]:
			var lean := maxf(float(q[1]) - 1.75, 0.0) * 0.22 * (1.0 - t)
			ring.append(Vector3(float(q[0]) * hw, float(q[1]) - float(s[2]) * (1.0 if float(q[1]) > 2.5 else 0.0), lerpf(-u, z1, t) + lean))
		for j in range(5, -1, -1):
			ring.append(Vector3(-ring[j].x, ring[j].y, ring[j].z))
		rings.append(ring)
	k.loft(rings, cab, true)
	_cap(k, rings[0], Vector3.FORWARD, cab)
	_cap(k, rings[4], Vector3.BACK, cab)
	k.kind = MeshKit.M_GLASS
	k.quad(Vector3(-w * 0.41, 1.80, -u - 0.012), Vector3(w * 0.41, 1.80, -u - 0.012), Vector3(w * 0.39, 2.62, -u + 0.17), Vector3(-w * 0.39, 2.62, -u + 0.17), Vector3(0, 0.2, -1), GLASS)
	k.kind = MeshKit.M_PAINT
	k.bevel_box(Vector3(0, 2.78, -u - 0.06), Vector3(w * 0.92, 0.10, 0.42), 0.03, body)                                     # visor
	k.bevel_box(Vector3(0, 3.14, -u + 0.55), Vector3(w * 0.70, 0.26, 0.10), 0.03, Color("e6dfca"))                          # name board
	k.box(Vector3(0, 1.66, -u - 0.012), Vector3(w * 0.80, 0.10, 0.02), Color("e6dfca"))
	k.kind = MeshKit.M_RUBBER
	k.bevel_box(Vector3(0, 1.30, -u - 0.01), Vector3(w * 0.62, 0.52, 0.05), 0.02, Color("161718"))
	k.kind = MeshKit.M_CHROME
	for j in 4:
		k.box(Vector3(0, 1.13 + 0.115 * j, -u - 0.045), Vector3(w * 0.58, 0.028, 0.02), RIM)
	k.kind = MeshKit.M_PAINT
	k.bevel_box(Vector3(0, 0.66, -u - 0.06), Vector3(w * 0.98, 0.34, 0.24), 0.05, Color("d6d0be"))
	for j in 6:
		k.box(Vector3(-0.95 + 0.38 * j, 0.60, -u - 0.186), Vector3(0.19, 0.09, 0.01), Color("a3271f"))
	for s: float in [-1.0, 1.0]:
		k.kind = MeshKit.M_GLASS
		k.quad(Vector3(s * (w * 0.49 + 0.006), 1.80, -u + 0.42), Vector3(s * (w * 0.49 + 0.006), 1.80, -u + 1.42), Vector3(s * (w * 0.479 + 0.006), 2.52, -u + 1.42), Vector3(s * (w * 0.479 + 0.006), 2.52, -u + 0.55), Vector3(s, 0, 0), GLASS)
		k.kind = MeshKit.M_RUBBER
		for z: float in [0.36, 1.52]:
			k.box(Vector3(s * (w * 0.49 + 0.002), 1.62, -u + z), Vector3(0.01, 1.75, 0.014), Color("0f1011"))
		k.tube(PackedVector3Array([Vector3(s * w * 0.48, 2.62, -u + 0.25), Vector3(s * (w * 0.5 + 0.20), 2.55, -u - 0.05), Vector3(s * (w * 0.5 + 0.20), 1.80, -u - 0.05), Vector3(s * w * 0.48, 1.75, -u + 0.2)]), 0.015, 5, TRIM)
		k.bevel_box(Vector3(s * (w * 0.5 + 0.20), 2.22, -u - 0.03), Vector3(0.20, 0.42, 0.07), 0.03, TRIM)
		k.kind = MeshKit.M_PAINT
		k.box(Vector3(s * (w * 0.49 + 0.004), 1.50, -u + 0.95), Vector3(0.012, 0.14, 1.75), Color("e6dfca"))
		_lamp(k, lk, Vector3(s * w * 0.40, 1.28, -u - 0.02), Vector2(0.27, 0.27), true)
		_lamp(k, lk, Vector3(s * w * 0.40, 0.86, u + 0.01), Vector2(0.30, 0.15), false)
		_arch(k, s * (w * 0.49 + 0.001), -u + 1.22, 0.50)
		_wheel(k, s * (w * 0.5 + 0.02), -u + 1.22, 0.50, 0.28, Color("a33a26"))
		for z: float in [u - 2.15, u - 1.05]:
			_wheel(k, s * (w * 0.5 - 0.02), z, 0.50, 0.44, Color("a33a26"))
		k.kind = MeshKit.M_RUBBER
		k.box(Vector3(s * w * 0.40, 0.62, u - 0.32), Vector3(0.44, 0.62, 0.02), Color("161617"))
	var z0 := z1 + 0.12
	var bl := u - z0
	var bz := z0 + bl * 0.5
	match v % 4:
		0, 3:                                                                                                             # painted wooden body: tarpaulin, or grain sacks
			_goods_body(k, w, z0, u, body)
			if v % 4 == 0:
				k.kind = MeshKit.M_PLASTER
				var tarp: Array = []
				for j in 9:
					var t := j / 8.0
					var top := 3.05 + 0.10 * sin(j * 2.3) - (0.45 if j == 0 or j == 8 else 0.0)
					tarp.append([Vector3(w * 0.49, 1.95, lerpf(z0, u, t)), Vector3(w * 0.48, 2.45, lerpf(z0, u, t)), Vector3(w * 0.40, top - 0.10, lerpf(z0, u, t)), Vector3(w * 0.18, top, lerpf(z0, u, t)), Vector3(-w * 0.18, top + 0.03, lerpf(z0, u, t)), Vector3(-w * 0.40, top - 0.12, lerpf(z0, u, t)), Vector3(-w * 0.48, 2.45, lerpf(z0, u, t)), Vector3(-w * 0.49, 1.95, lerpf(z0, u, t))])
				var sheet := Color("3c5a48") if v == 0 else Color("6b5a3a")
				k.loft(tarp, sheet, true)
				_cap(k, tarp[0], Vector3.FORWARD, sheet)
				_cap(k, tarp[8], Vector3.BACK, sheet)
				for j: int in [2, 4, 6]:
					var pts := PackedVector3Array()
					for q: Vector3 in tarp[j]:
						pts.append(q * Vector3(1.012, 1.004, 1.0))
					k.tube(pts, 0.014, 4, Color("b9a878"))
			else:
				k.kind = MeshKit.M_PLASTER
				for row in 2:
					for a in 6:
						for b in 3:
							k.blob(Vector3(-0.76 + 0.76 * b, 2.05 + 0.34 * row, z0 + 0.55 + (bl - 1.0) * a / 5.0), Vector3(0.40, 0.20, 0.50), 7, 4, Color("b39f74").darkened(0.05 * ((a + b + row) % 3)), a + b * 3, 0.08)
		1:                                                                                                                # closed container body
			k.kind = MeshKit.M_SHEET
			k.bevel_box(Vector3(0, 2.22, bz), Vector3(w, 2.36, bl), 0.03, Color("c9ccca"))
			k.kind = MeshKit.M_PAINT
			for s: float in [-1.0, 1.0]:
				k.box(Vector3(s * (w * 0.5 + 0.004), 2.2, bz), Vector3(0.01, 0.42, bl - 0.3), body)
			k.kind = MeshKit.M_STEEL
			for x: float in [-0.62, -0.12, 0.12, 0.62]:
				_strip(k, Vector3(x, 1.12, u + 0.02), Vector3(x, 3.30, u + 0.02), 0.022, RIM)
			k.box(Vector3(0, 1.0, bz), Vector3(w, 0.12, bl), Color("2b2c2e"))
		_:                                                                                                                # tanker
			k.kind = MeshKit.M_STEEL
			var tank := PackedVector2Array([Vector2(0.0, -bl * 0.5), Vector2(0.62, -bl * 0.5 + 0.05), Vector2(1.0, -bl * 0.5 + 0.22), Vector2(1.08, -bl * 0.5 + 0.45), Vector2(1.08, bl * 0.5 - 0.45), Vector2(1.0, bl * 0.5 - 0.22), Vector2(0.62, bl * 0.5 - 0.05), Vector2(0.0, bl * 0.5)])
			k.lathe(Vector3(0, 2.08, bz), tank, 22, Color("c3c7c8"), 2)
			for j in 4:
				k.lathe(Vector3(0, 2.08, z0 + 0.7 + (bl - 1.4) * j / 3.0), PackedVector2Array([Vector2(1.08, -0.04), Vector2(1.10, -0.04), Vector2(1.10, 0.04), Vector2(1.08, 0.04)]), 22, Color("8d9194"), 2)
			k.kind = MeshKit.M_PAINT
			k.lathe(Vector3(0, 2.08, bz), PackedVector2Array([Vector2(1.083, -0.45), Vector2(1.083, 0.45)]), 22, body, 2)
			k.kind = MeshKit.M_STEEL
			for j in 3:
				k.cylinder(Vector3(0, 3.20, z0 + 1.1 + (bl - 2.2) * j / 2.0), 0.24, 0.16, 12, Color("8d9194"), 1)
			for s: float in [-1.0, 1.0]:
				_strip(k, Vector3(s * 0.36, 3.42, z0 + 0.6), Vector3(s * 0.36, 3.42, u - 0.6), 0.018, RIM)
				k.box(Vector3(s * w * 0.40, 1.12, bz), Vector3(0.44, 0.08, bl), Color("38393b"))
	k.kind = MeshKit.M_STEEL
	k.bevel_box(Vector3(0, 0.60, u - 0.06), Vector3(w * 0.90, 0.14, 0.12), 0.03, Color("8f2a1e"))
	_plate(k, 0.80, u + 0.02, false)
	k.shade_below(0.3, 1.3, 0.55)

# The Indian painted goods body: planked sides with bright posts, rails and panels.
static func _goods_body(k: MeshKit, w: float, z0: float, z1: float, col: Color) -> void:
	var zc := (z0 + z1) * 0.5
	var bl := z1 - z0
	k.kind = MeshKit.M_PLANKS
	k.box(Vector3(0, 1.05, zc), Vector3(w, 0.14, bl), Color("7a624a"))
	k.kind = MeshKit.M_PAINT
	var posts := Color("a3271f")
	var rail := Color("c98f1e")
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(s * (w * 0.5 - 0.03), 1.62, zc), Vector3(0.06, 1.06, bl), col)
		k.box(Vector3(s * (w * 0.5 + 0.004), 1.96, zc), Vector3(0.03, 0.22, bl - 0.1), Color("ddd5bd"))
		for j in 7:
			k.bevel_box(Vector3(s * (w * 0.5 + 0.012), 1.62, z0 + 0.06 + (bl - 0.12) * j / 6.0), Vector3(0.07, 1.10, 0.09), 0.015, posts)
		for j in 6:
			var c := Vector3(s * (w * 0.5 + 0.022), 1.96, z0 + 0.06 + (bl - 0.12) * (j + 0.5) / 6.0)
			k.panel(PackedVector3Array([c + Vector3(0, 0.08, 0), c + Vector3(0, 0, 0.12), c + Vector3(0, -0.08, 0), c + Vector3(0, 0, -0.12)]), Vector3(s, 0, 0), Color("2b6a45") if j % 2 == 0 else posts)
		for y: float in [1.10, 2.16]:
			k.bevel_box(Vector3(s * (w * 0.5 + 0.004), y, zc), Vector3(0.09, 0.09, bl), 0.02, rail)
	for z: float in [z0 + 0.03, z1 - 0.03]:
		k.box(Vector3(0, 1.62, z), Vector3(w - 0.1, 1.06, 0.06), col)
		k.bevel_box(Vector3(0, 2.16, z), Vector3(w, 0.09, 0.09), 0.02, rail)
	k.box(Vector3(0, 1.62, z1 + 0.004), Vector3(w * 0.52, 0.62, 0.012), Color("ddd5bd"))
	k.box(Vector3(0, 1.62, z1 + 0.010), Vector3(w * 0.48, 0.50, 0.012), posts)

# ---------------------------------------------------------------- tractor
static func _tractor(k: MeshKit, lk: MeshKit, v: int) -> void:
	var col := Color("9c261d") if v % 2 == 0 else Color("1f5283")
	k.kind = MeshKit.M_PAINT
	var hood: Array = []
	for s: Array in [[-1.62, 0.50, 0.92, 1.28], [-1.56, 0.62, 0.84, 1.42], [-1.30, 0.66, 0.82, 1.50], [-0.30, 0.70, 0.82, 1.54], [-0.12, 0.70, 0.84, 1.50]]:
		hood.append(_slice(float(s[0]), float(s[1]), float(s[2]), float(s[3]), 0.86, 0.03))
	k.loft(hood, col)
	_cap(k, hood[0], Vector3.FORWARD, Color("1a1b1c"))
	_cap(k, hood[4], Vector3.BACK, Color("1a1b1c"))
	k.kind = MeshKit.M_STEEL
	k.bevel_box(Vector3(0, 0.72, -0.55), Vector3(0.46, 0.40, 1.9), 0.05, Color("3a3b3c"))
	k.bevel_box(Vector3(0, 0.80, 0.80), Vector3(0.70, 0.50, 0.9), 0.06, Color("3a3b3c"))
	k.tube(PackedVector3Array([Vector3(0.24, 1.45, -1.0), Vector3(0.24, 2.25, -1.0)]), 0.035, 8, Color("2a2a2a"))
	_strip(k, Vector3(-0.72, 0.42, -1.25), Vector3(0.72, 0.42, -1.25), 0.05, Color("3a3b3c"))
	_strip(k, Vector3(0, 1.10, 0.02), Vector3(0, 1.48, 0.20), 0.025, TRIM)
	k.lathe(Vector3(0, 1.49, 0.21), PackedVector2Array([Vector2(0.185, -0.012), Vector2(0.20, 0.0), Vector2(0.185, 0.012), Vector2(0.17, 0.0), Vector2(0.185, -0.012)]), 14, TRIM, 1)
	for s: float in [-1.0, 1.0]:
		_wheel(k, s * 0.82, -1.25, 0.40, 0.20, Color("c9c2b0"))
		_wheel(k, s * 1.02, 0.80, 0.74, 0.40, Color("c9c2b0"))
		k.kind = MeshKit.M_PAINT
		k.arc_band(0.80, 0.74, 0.80, 0.84, s * 0.80 - 0.22, s * 0.80 + 0.22, 15.0, 165.0, 9, col)
		_strip(k, Vector3(s * 0.62, 1.45, 0.62), Vector3(s * 0.62, 2.36, 0.62), 0.022, TRIM)
		_strip(k, Vector3(s * 0.62, 1.45, 1.20), Vector3(s * 0.62, 2.36, 1.20), 0.022, TRIM)
		_lamp(k, lk, Vector3(s * 0.22, 1.20, -1.62), Vector2(0.15, 0.13), true)
		_lamp(k, lk, Vector3(s * 0.80, 1.36, 1.52), Vector2(0.10, 0.10), false)
	k.kind = MeshKit.M_PLASTER
	k.bevel_box(Vector3(0, 2.40, 0.80), Vector3(1.45, 0.06, 1.30), 0.03, Color("c3bda8"))
	_person(k, Vector3(0, 1.22, 0.78), Color("c9c2b0"), false)
	k.kind = MeshKit.M_STEEL                                               # a cultivator carried on the three-point hitch
	for s: float in [-1.0, 1.0]:
		_strip(k, Vector3(s * 0.34, 0.62, 1.2), Vector3(s * 0.42, 0.72, 2.1), 0.035, TRIM)
	_strip(k, Vector3(0, 1.05, 1.2), Vector3(0, 1.20, 2.2), 0.03, TRIM)
	for z: float in [2.1, 2.7]:
		k.bevel_box(Vector3(0, 0.72, z), Vector3(1.70, 0.09, 0.09), 0.02, Color("c98f1e"))
	for s: float in [-0.75, 0.0, 0.75]:
		_strip(k, Vector3(s, 0.72, 2.1), Vector3(s, 0.72, 2.7), 0.035, Color("c98f1e"))
	for j in 9:
		var z := 2.1 if j % 2 == 0 else 2.7
		k.tube(PackedVector3Array([Vector3(-0.8 + 0.2 * j, 0.72, z), Vector3(-0.8 + 0.2 * j, 0.50, z + 0.16), Vector3(-0.8 + 0.2 * j, 0.24, z + 0.02)]), 0.022, 5, Color("55585b"))
	for kit: MeshKit in [k, lk]:                                           # centre the whole outfit on its collision box
		for j in kit.v.size():
			kit.v[j].z -= 0.62
