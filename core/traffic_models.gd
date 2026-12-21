extends RefCounted
# Low-polygon bodies for the ambient traffic (cars, SUVs, motorcycles, auto-rickshaws, buses, trucks, tractors,
# vans), all original shapes built with MeshKit. Each model is two meshes: the body (lit, vertex colours) and the
# lamps (bright, unshaded), so the lamps can be switched on at night and in rain without touching the body.
# Frame: the vehicle's centre on the ground, forward is -z, width along x, up is +y. Sizes follow data/traffic.json.
# The colours are an invented palette (nothing here copies a make, model or livery).
# Caller: core/traffic_view.gd asks for build(kind, variant); results are cached, so each kind and colour is built once.

const MeshKit = preload("res://core/mesh_kit.gd")

static var _cache := {}

const GLASS := Color("22343f")
const TYRE := Color("1b1d20")
const HUB := Color("9aa1a6")
const TRIM := Color("2a2e33")
const LAMP_FRONT := Color("fff3c8")
const LAMP_REAR := Color("ff3b2e")
const CAR_COLOURS := ["e8e8e4", "b9bdc2", "c0392b", "26456f", "3a3f46", "d9a521"]
const BUS_LIVERIES := [["b7352c", "f1ebd8"], ["24527a", "f1ebd8"], ["2f7a4f", "f1ebd8"], ["d98d1f", "f1ebd8"], ["6a3d86", "efe9dc"], ["9a2f2f", "dadada"]]
const TRUCK_COLOURS := ["d9a521", "2d6aa0", "c0392b", "2f7a4f", "e8e8e4", "d9742b"]
const SHIRTS := ["c0392b", "26456f", "e8e8e4", "2f7a4f", "d9a521", "6a3d86"]

# {"body": ArrayMesh, "lamps": ArrayMesh} for a kind and colour variant (0..5).
static func build(kind: String, variant: int) -> Dictionary:
	var key := "%s|%d" % [kind, variant % 6]
	if _cache.has(key):
		return _cache[key]
	var k := MeshKit.new()
	var lk := MeshKit.new()
	var v := variant % 6
	match kind:
		"car":
			_passenger(k, lk, 4.2, 1.75, 0.55, 0.62, Color(CAR_COLOURS[v]), false)
		"suv":
			_passenger(k, lk, 4.7, 1.85, 0.75, 0.72, Color(CAR_COLOURS[(v + 2) % 6]), true)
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
	var out := {"body": k.to_mesh(MeshKit.material(0.8)), "lamps": lk.to_mesh(_lamp_material()), "tris": k.triangles() + lk.triangles()}
	_cache[key] = out
	return out

static func _lamp_material() -> StandardMaterial3D:
	var m := MeshKit.material(1.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

static func _wheel(k: MeshKit, x: float, y: float, z: float, r: float, w: float) -> void:
	k.cylinder(Vector3(x, y, z), r, w, 8, TYRE, 0, true)
	k.cylinder(Vector3(x + signf(x) * w * 0.02, y, z), r * 0.55, w * 1.02, 8, HUB, 0, true)

static func _lamps(lk: MeshKit, w: float, front_z: float, rear_z: float, y_front: float, y_rear: float, size: float) -> void:
	for s in [-1.0, 1.0]:
		var sx: float = s
		lk.box(Vector3(sx * w * 0.36, y_front, front_z), Vector3(size, size * 0.7, 0.06), LAMP_FRONT)
		lk.box(Vector3(sx * w * 0.38, y_rear, rear_z), Vector3(size, size * 0.6, 0.06), LAMP_REAR)

# A car or an SUV: a body block, a glass cabin with a coloured roof, bumpers and four wheels.
static func _passenger(k: MeshKit, lk: MeshKit, l: float, w: float, body_h: float, cabin_h: float, col: Color, tall: bool) -> void:
	var hl := l * 0.5
	var base := 0.28 if not tall else 0.34
	k.box(Vector3(0, base + body_h * 0.5, 0), Vector3(w, body_h, l), col)
	k.box(Vector3(0, base + 0.04, 0), Vector3(w + 0.02, 0.1, l - 0.1), TRIM)                      # sill and underbody
	var top := base + body_h
	var f := l / 4.2
	var cab: PackedVector2Array
	if tall:
		cab = PackedVector2Array([Vector2(-1.15 * f, top), Vector2(-0.75 * f, top + cabin_h), Vector2(1.55 * f, top + cabin_h), Vector2(1.9 * f, top)])
	else:
		cab = PackedVector2Array([Vector2(-0.95 * f, top), Vector2(-0.4 * f, top + cabin_h), Vector2(0.75 * f, top + cabin_h), Vector2(1.15 * f, top)])
	k.prism_zy(cab, -w * 0.44, w * 0.44, GLASS)
	var rz0: float = cab[1].x
	var rz1: float = cab[2].x
	k.box(Vector3(0, top + cabin_h + 0.02, (rz0 + rz1) * 0.5), Vector3(w * 0.9, 0.05, rz1 - rz0 + 0.06), col)       # roof
	for s in [-1.0, 1.0]:                                                                               # door pillars
		var sx: float = s
		k.box(Vector3(sx * w * 0.445, top + cabin_h * 0.5, (rz0 + rz1) * 0.5), Vector3(0.05, cabin_h * 0.96, 0.08), col)
	k.box(Vector3(0, base + 0.12, -hl + 0.02), Vector3(w + 0.04, 0.22, 0.2), TRIM)                      # bumpers
	k.box(Vector3(0, base + 0.12, hl - 0.02), Vector3(w + 0.04, 0.22, 0.2), TRIM)
	k.box(Vector3(0, base + body_h * 0.6, -hl - 0.005), Vector3(w * 0.5, 0.18, 0.02), TRIM)          # grille
	var wr := 0.31 if not tall else 0.36
	for z in [-hl * 0.62, hl * 0.62]:
		for s in [-1.0, 1.0]:
			var sx: float = s
			_wheel(k, sx * (w * 0.5 - 0.1), wr, z, wr, 0.22)
	_lamps(lk, w, -hl - 0.02, hl + 0.02, base + body_h * 0.62, base + body_h * 0.72, 0.28)

static func _van(k: MeshKit, lk: MeshKit, l: float, w: float, col: Color) -> void:
	var hl := l * 0.5
	k.box(Vector3(0, 0.3 + 0.55, 0.25), Vector3(w, 1.1, l - 0.5), col)
	k.prism_zy(PackedVector2Array([Vector2(-hl, 0.3), Vector2(-hl, 1.0), Vector2(-hl + 0.7, 1.65), Vector2(-hl + 1.2, 1.65), Vector2(-hl + 1.2, 0.3)]), -w * 0.5, w * 0.5, col)
	k.box(Vector3(0, 1.4 + 0.3, 0.45), Vector3(w, 0.6, l - 1.45), col)                                       # high roof over the load area
	k.box(Vector3(0, 1.28, -hl + 0.5), Vector3(w + 0.01, 0.46, 0.8), GLASS)                                  # windscreen and door glass
	k.box(Vector3(0, 0.38, -hl + 0.04), Vector3(w + 0.04, 0.22, 0.2), TRIM)
	k.box(Vector3(0, 0.38, hl - 0.04), Vector3(w + 0.04, 0.22, 0.2), TRIM)
	for z in [-hl * 0.6, hl * 0.6]:
		for s in [-1.0, 1.0]:
			var sx: float = s
			_wheel(k, sx * (w * 0.5 - 0.1), 0.34, z, 0.34, 0.24)
	_lamps(lk, w, -hl - 0.02, hl + 0.02, 0.82, 0.95, 0.3)

# A motorcycle with a rider: two wheels, tank, seat, handlebar, a helmeted rider in a coloured shirt.
static func _bike(k: MeshKit, lk: MeshKit, shirt: Color, paint: Color) -> void:
	for z in [-0.7, 0.72]:
		k.cylinder(Vector3(0, 0.33, z), 0.33, 0.1, 10, TYRE, 0, true)
		k.cylinder(Vector3(0, 0.33, z), 0.17, 0.12, 8, HUB, 0, true)
	k.box(Vector3(0, 0.62, 0.0), Vector3(0.18, 0.18, 1.1), TRIM)
	k.box(Vector3(0, 0.82, -0.18), Vector3(0.28, 0.24, 0.5), paint)                                           # tank
	k.box(Vector3(0, 0.78, 0.38), Vector3(0.3, 0.1, 0.7), TRIM)                                               # seat
	k.box(Vector3(0, 0.55, -0.62), Vector3(0.08, 0.6, 0.08), HUB)                                             # fork
	k.box(Vector3(0, 1.05, -0.58), Vector3(0.7, 0.05, 0.05), TRIM)                                            # handlebar
	k.box(Vector3(0, 0.5, 0.72), Vector3(0.25, 0.08, 0.5), paint)                                             # rear mudguard
	k.box(Vector3(0.0, 1.22, 0.32), Vector3(0.42, 0.62, 0.26), shirt)                                         # torso
	k.blob(Vector3(0, 1.66, 0.2), Vector3(0.17, 0.19, 0.17), 8, 4, Color("e8e8e4"), 3, 0.0)                   # helmet
	for s in [-1.0, 1.0]:
		var sx: float = s
		k.box(Vector3(sx * 0.2, 0.92, 0.12), Vector3(0.14, 0.14, 0.55), Color("3a4a6a"))                      # legs
		k.box(Vector3(sx * 0.3, 1.05, -0.1), Vector3(0.1, 0.1, 0.62), shirt)                                  # arms
	lk.box(Vector3(0, 0.95, -0.82), Vector3(0.2, 0.16, 0.06), LAMP_FRONT)
	lk.box(Vector3(0, 0.62, 1.0), Vector3(0.16, 0.1, 0.05), LAMP_REAR)

# A three-wheeled auto-rickshaw: one front wheel, a canopy body in yellow and green, a black roof.
static func _auto(k: MeshKit, lk: MeshKit, v: int) -> void:
	var lower := Color("e0b422") if v % 2 == 0 else Color("2f7a4f")
	var upper := Color("2f7a4f") if v % 2 == 0 else Color("e0b422")
	k.box(Vector3(0, 0.62, 0.3), Vector3(1.3, 0.55, 1.7), lower)
	k.box(Vector3(0, 0.55, -0.85), Vector3(0.52, 0.5, 0.7), upper)                                            # nose
	k.prism_zy(PackedVector2Array([Vector2(-0.55, 0.9), Vector2(-0.35, 1.7), Vector2(1.1, 1.7), Vector2(1.15, 0.9)]), -0.62, 0.62, GLASS)
	k.box(Vector3(0, 1.74, 0.38), Vector3(1.38, 0.07, 1.5), Color("202326"))                                  # roof
	for s in [-1.0, 1.0]:
		var sx: float = s
		k.box(Vector3(sx * 0.64, 1.3, 1.1), Vector3(0.06, 0.8, 0.08), Color("202326"))
		_wheel(k, sx * 0.62, 0.27, 0.78, 0.27, 0.16)
	_wheel(k, 0.0, 0.27, -1.0, 0.27, 0.16)
	k.box(Vector3(0, 0.78, 0.0), Vector3(0.9, 0.12, 0.5), Color("23272a"))
	lk.box(Vector3(0, 0.8, -1.2), Vector3(0.2, 0.16, 0.06), LAMP_FRONT)
	for s in [-1.0, 1.0]:
		var sx: float = s
		lk.box(Vector3(sx * 0.5, 0.72, 1.17), Vector3(0.16, 0.1, 0.05), LAMP_REAR)

# A single-deck bus: two-tone body, a band of side windows, a windscreen, a roof rack, six wheels.
static func _bus(k: MeshKit, lk: MeshKit, l: float, w: float, livery: Array) -> void:
	var hl := l * 0.5
	var lower := Color(String(livery[0]))
	var upper := Color(String(livery[1]))
	k.box(Vector3(0, 0.95, 0), Vector3(w, 1.15, l), lower)
	k.box(Vector3(0, 2.0, 0), Vector3(w, 1.05, l), upper)
	k.box(Vector3(0, 2.62, 0), Vector3(w * 0.96, 0.18, l - 0.1), lower)                                       # roof edge
	for s in [-1.0, 1.0]:
		var sx: float = s
		k.box(Vector3(sx * (w * 0.5 + 0.004), 2.08, 0.1), Vector3(0.02, 0.62, l - 1.6), GLASS)               # window band
		for z in [-3.6, -1.8, 0.0, 1.8, 3.6]:
			k.box(Vector3(sx * (w * 0.5 + 0.01), 2.08, z), Vector3(0.02, 0.62, 0.08), upper)                # window pillars
	k.box(Vector3(0, 2.1, -hl - 0.004), Vector3(w * 0.88, 0.8, 0.02), GLASS)                                   # windscreen
	k.box(Vector3(0, 2.62, -hl - 0.004), Vector3(w * 0.5, 0.2, 0.02), Color("101214"))                          # route board
	k.box(Vector3(0, 0.45, -hl + 0.02), Vector3(w + 0.04, 0.3, 0.24), TRIM)
	k.box(Vector3(0, 0.45, hl - 0.02), Vector3(w + 0.04, 0.3, 0.24), TRIM)
	k.box(Vector3(0, 2.85, 0.4), Vector3(w * 0.8, 0.14, l * 0.55), Color("5b5f63"))                             # luggage rack
	for z in [-hl + 1.6, hl - 2.0, hl - 3.3]:
		for s in [-1.0, 1.0]:
			var sx: float = s
			_wheel(k, sx * (w * 0.5 - 0.15), 0.52, z, 0.52, 0.3)
	_lamps(lk, w, -hl - 0.03, hl + 0.03, 0.95, 1.2, 0.32)

# A rigid goods truck: a cab and one of several bodies (loaded tarpaulin, closed box, tanker, sacks).
static func _truck(k: MeshKit, lk: MeshKit, l: float, w: float, v: int) -> void:
	var hl := l * 0.5
	var cab_col := Color(TRUCK_COLOURS[v])
	var body_col := Color(TRUCK_COLOURS[(v + 3) % 6])
	k.box(Vector3(0, 0.62, 0), Vector3(w * 0.9, 0.3, l), Color("30343a"))                                      # chassis
	k.prism_zy(PackedVector2Array([Vector2(-hl, 0.78), Vector2(-hl, 2.45), Vector2(-hl + 0.1, 3.0), Vector2(-hl + 1.75, 3.0), Vector2(-hl + 1.75, 0.78)]), -w * 0.5, w * 0.5, cab_col)
	k.box(Vector3(0, 2.4, -hl - 0.005), Vector3(w * 0.84, 0.72, 0.02), GLASS)                                   # windscreen
	for s in [-1.0, 1.0]:
		var sx: float = s
		k.box(Vector3(sx * (w * 0.5 + 0.005), 2.42, -hl + 0.9), Vector3(0.02, 0.62, 0.9), GLASS)
	k.box(Vector3(0, 1.08, -hl - 0.01), Vector3(w * 0.7, 0.55, 0.04), Color("23272b"))                           # grille
	k.box(Vector3(0, 0.62, -hl - 0.02), Vector3(w + 0.04, 0.3, 0.22), TRIM)                                    # bumper
	var bz := -hl + 1.95
	var bl := l - 1.95
	match v % 4:
		0:                                                                                                     # tarpaulin load over a flatbed
			k.box(Vector3(0, 1.0, bz + bl * 0.5), Vector3(w, 0.16, bl), Color("5a4a3a"))
			k.prism_xy(PackedVector2Array([Vector2(-w * 0.5, 1.08), Vector2(-w * 0.5, 2.5), Vector2(-w * 0.3, 3.1), Vector2(w * 0.3, 3.1), Vector2(w * 0.5, 2.5), Vector2(w * 0.5, 1.08)]), bz, bz + bl, Color("4f6a4a"))
		1:                                                                                                     # closed box body
			k.box(Vector3(0, 2.15, bz + bl * 0.5), Vector3(w, 2.3, bl), Color("dfe3e1"))
			k.box(Vector3(0, 1.0, bz + bl * 0.5), Vector3(w, 0.16, bl), Color("30343a"))
			k.box(Vector3(0, 2.15, bz + bl * 0.5), Vector3(w + 0.02, 0.18, bl - 0.2), body_col)
		2:                                                                                                     # tanker
			k.box(Vector3(0, 1.0, bz + bl * 0.5), Vector3(w, 0.16, bl), Color("30343a"))
			k.cylinder(Vector3(0, 2.05, bz + bl * 0.5), 1.15, bl, 12, Color("cfd3d4"), 2, true)
			k.box(Vector3(0, 3.28, bz + bl * 0.5), Vector3(0.7, 0.14, 0.7), TRIM)
		_:                                                                                                     # open body with sacks
			k.box(Vector3(0, 1.0, bz + bl * 0.5), Vector3(w, 0.16, bl), Color("5a4a3a"))
			for s in [-1.0, 1.0]:
				var sx: float = s
				k.box(Vector3(sx * (w * 0.5 - 0.04), 1.55, bz + bl * 0.5), Vector3(0.08, 1.0, bl), body_col)
			k.box(Vector3(0, 1.85, bz + bl * 0.5), Vector3(w - 0.2, 1.3, bl - 0.15), Color("d9c9a0"))
			k.box(Vector3(0, 2.55, bz + bl * 0.5), Vector3(w - 0.5, 0.35, bl - 0.6), Color("cdbb8e"))
	k.box(Vector3(0, 0.5, hl - 0.04), Vector3(w * 0.9, 0.2, 0.2), TRIM)
	for z in [-hl + 1.2, hl - 1.9, hl - 0.95]:
		for s in [-1.0, 1.0]:
			var sx: float = s
			_wheel(k, sx * (w * 0.5 - 0.17), 0.5, z, 0.5, 0.3)
	_lamps(lk, w, -hl - 0.03, hl + 0.03, 0.95, 0.85, 0.3)

# A tractor with a canopy: small front wheels, large rear wheels, an upright exhaust.
static func _tractor(k: MeshKit, lk: MeshKit, v: int) -> void:
	var col := Color("2f7a4f") if v % 2 == 0 else Color("c0392b")
	k.box(Vector3(0, 1.0, -0.7), Vector3(0.9, 0.85, 2.0), col)                                                # engine and bonnet
	k.box(Vector3(0, 0.82, 0.55), Vector3(1.1, 0.5, 1.4), Color("30343a"))
	k.box(Vector3(0, 1.28, -1.62), Vector3(0.7, 0.3, 0.2), TRIM)                                              # grille
	k.box(Vector3(0, 1.95, 0.62), Vector3(1.5, 0.07, 1.4), Color("202326"))                                    # canopy roof
	for s in [-1.0, 1.0]:
		var sx: float = s
		for z in [-0.05, 1.25]:
			k.box(Vector3(sx * 0.7, 1.45, z), Vector3(0.06, 1.0, 0.07), Color("202326"))
		_wheel(k, sx * 0.88, 0.75, 0.85, 0.75, 0.42)
		_wheel(k, sx * 0.72, 0.4, -1.5, 0.4, 0.2)
	k.box(Vector3(0, 1.5, 0.66), Vector3(0.5, 0.12, 0.5), Color("23272a"))                                     # seat
	k.cylinder(Vector3(0.28, 1.95, -1.1), 0.05, 0.9, 6, Color("3a3d40"), 1, true)                              # exhaust
	lk.box(Vector3(-0.3, 1.2, -1.74), Vector3(0.2, 0.14, 0.06), LAMP_FRONT)
	lk.box(Vector3(0.3, 1.2, -1.74), Vector3(0.2, 0.14, 0.06), LAMP_FRONT)
	lk.box(Vector3(0.0, 0.95, 1.7), Vector3(0.3, 0.12, 0.05), LAMP_REAR)
