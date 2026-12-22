extends RefCounted
# The goods bodies that are not the open one: closed box, refrigerated box, tanker, tipper and container. Original
# low-polygon shapes in truck space (see truck_model.gd), between z0 (behind the cab) and z1 (the tail).
# Caller: core/truck_model.gd.

const MeshKit = preload("res://core/mesh_kit.gd")

const DARK := Color("26292b")
const STEEL := Color("8b9296")
const CREAM := Color("efe6cc")
const RED := Color("b81a14")
const FLOOR := 1.12

static func add(k: MeshKit, kind: String, col: Color, z0: float, z1: float) -> void:
	k.kind = MeshKit.M_STEEL
	for q in 8:
		k.box(Vector3(0, 1.04, z0 + 0.3 + q * 0.82), Vector3(2.36, 0.12, 0.08), DARK)
	match kind:
		"box":
			_box(k, col, z0, z1, 3.78, MeshKit.M_SHEET)
		"reefer":
			_box(k, Color("e9ecec"), z0, z1, 3.86, MeshKit.M_PAINT)
			_cooler(k, z0, col)
		"container":
			_box(k, col, z0 + 0.12, z1, 3.72, MeshKit.M_SHEET)
			k.kind = MeshKit.M_STEEL
			for x: float in [-1.15, 1.15]:                         # corner castings
				for z: float in [z0 + 0.22, z1 - 0.09]:
					for y: float in [FLOOR + 0.08, 3.68]:
						k.bevel_box(Vector3(x, y, z), Vector3(0.20, 0.18, 0.20), 0.02, col.darkened(0.35))
		"tanker":
			_tank(k, col, z0, z1)
		"tipper":
			_bucket(k, col, z0, z1)

static func _box(k: MeshKit, col: Color, z0: float, z1: float, top: float, wall: int) -> void:
	var zm := (z0 + z1) * 0.5
	var ln := z1 - z0
	k.kind = wall
	for s: float in [-1.0, 1.0]:
		var x := s * 1.23
		k.quad(Vector3(x, FLOOR, z0), Vector3(x, FLOOR, z1), Vector3(x, top, z1), Vector3(x, top, z0), Vector3(s, 0, 0), col)
	k.quad(Vector3(-1.23, FLOOR, z0), Vector3(1.23, FLOOR, z0), Vector3(1.23, top, z0), Vector3(-1.23, top, z0), Vector3.FORWARD, col)
	k.kind = MeshKit.M_PAINT
	k.quad(Vector3(-1.23, top, z0), Vector3(1.23, top, z0), Vector3(1.23, top, z1), Vector3(-1.23, top, z1), Vector3.UP, col.lightened(0.08))
	for s: float in [-1.0, 1.0]:                                   # the two rear doors, their rods, hinges and handles
		k.quad(Vector3(s * 0.02, FLOOR + 0.05, z1), Vector3(s * 1.21, FLOOR + 0.05, z1), Vector3(s * 1.21, top - 0.05, z1), Vector3(s * 0.02, top - 0.05, z1), Vector3.BACK, col.lightened(0.05))
	k.kind = MeshKit.M_STEEL
	for s: float in [-1.0, 1.0]:
		for x: float in [0.28, 0.86]:
			k.tube(PackedVector3Array([Vector3(s * x, FLOOR + 0.06, z1 + 0.035), Vector3(s * x, top - 0.08, z1 + 0.035)]), 0.018, 6, STEEL)
			k.bevel_box(Vector3(s * x + s * 0.09, 1.95, z1 + 0.05), Vector3(0.22, 0.045, 0.03), 0.01, STEEL)
		for y: float in [1.45, 2.4, 3.35]:
			k.bevel_box(Vector3(s * 1.17, y, z1 + 0.02), Vector3(0.12, 0.09, 0.05), 0.01, DARK)
		k.bevel_box(Vector3(s * 1.235, FLOOR + 0.02, zm), Vector3(0.07, 0.16, ln), 0.015, col.darkened(0.45))      # rails and corner posts
		k.bevel_box(Vector3(s * 1.225, top, zm), Vector3(0.07, 0.10, ln), 0.02, col.darkened(0.30))
		for z: float in [z0, z1]:
			k.bevel_box(Vector3(s * 1.225, (FLOOR + top) * 0.5, z), Vector3(0.09, top - FLOOR, 0.09), 0.02, col.darkened(0.30))
	k.bevel_box(Vector3(0, top, z1), Vector3(2.5, 0.10, 0.09), 0.02, col.darkened(0.30))
	k.kind = MeshKit.M_SIGN
	for s: float in [-1.0, 1.0]:                                   # reflective tape along the foot
		for j in 12:
			var z := z0 + 0.3 + j * (ln - 0.6) / 11.0
			k.quad(Vector3(s * 1.2725, FLOOR - 0.02, z - 0.12), Vector3(s * 1.2725, FLOOR - 0.02, z + 0.12), Vector3(s * 1.2725, FLOOR + 0.05, z + 0.12), Vector3(s * 1.2725, FLOOR + 0.05, z - 0.12), Vector3(s, 0, 0), RED if j % 2 == 0 else Color("e4e2d6"))

static func _cooler(k: MeshKit, z0: float, stripe: Color) -> void:
	k.kind = MeshKit.M_PAINT
	k.bevel_box(Vector3(0, 3.42, z0 - 0.02), Vector3(1.8, 0.72, 0.40), 0.10, Color("dfe3e4"))
	k.kind = MeshKit.M_PLAIN
	for j in 5:
		k.box(Vector3(0, 3.20 + j * 0.10, z0 - 0.226), Vector3(1.4, 0.045, 0.01), DARK)
	k.kind = MeshKit.M_PAINT
	for s: float in [-1.0, 1.0]:                                   # a wave of blue along the side
		for j in 14:
			var a := z0 + 0.15 + j * 0.435
			var y0 := 2.05 + 0.16 * sin(j * 0.55)
			var y1 := 2.05 + 0.16 * sin((j + 1) * 0.55)
			k.quad(Vector3(s * 1.233, y0, a), Vector3(s * 1.233, y1, a + 0.435), Vector3(s * 1.233, y1 + 0.30, a + 0.435), Vector3(s * 1.233, y0 + 0.30, a), Vector3(s, 0, 0), stripe)

static func _tank(k: MeshKit, col: Color, z0: float, z1: float) -> void:
	k.kind = MeshKit.M_CHROME if col.s < 0.1 else MeshKit.M_PAINT
	var rings: Array = []
	for e: Array in [[z0 + 0.10, 0.80], [z0 + 0.16, 0.95], [z0 + 0.30, 1.0], [0.3, 1.0], [2.4, 1.0], [z1 - 0.34, 1.0], [z1 - 0.20, 0.95], [z1 - 0.14, 0.80]]:
		var ring: Array = []
		for j in 24:                                               # a wide, flattened oval
			var a := TAU * j / 24.0
			var c := cos(a)
			var s := sin(a)
			ring.append(Vector3(signf(c) * pow(absf(c), 0.8) * 1.20 * float(e[1]), 2.16 + signf(s) * pow(absf(s), 0.8) * 0.86 * float(e[1]), float(e[0])))
		rings.append(ring)
	k.loft(rings, col)
	for e: int in [0, rings.size() - 1]:
		var ring: Array = rings[e]
		for q in ring.size() - 2:
			k.tri(ring[0], ring[q + 1], ring[q + 2], Vector3(0, 0, -1 if e == 0 else 1), col.darkened(0.06))
	k.kind = MeshKit.M_PAINT
	for z: float in [z0 + 0.75, 0.55, 2.10, z1 - 0.75]:            # saddles
		k.box(Vector3(0, 1.22, z), Vector3(1.9, 0.34, 0.12), DARK)
	k.box(Vector3(0, 3.05, 1.3), Vector3(0.62, 0.05, 5.0), Color("5b6164"))                                        # walkway and hatches
	k.kind = MeshKit.M_STEEL
	for z: float in [-0.6, 1.3, 3.2]:
		k.lathe(Vector3(0, 3.07, z), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.28, 0.0), Vector2(0.28, 0.12), Vector2(0.22, 0.17), Vector2(0.0, 0.18)]), 14, STEEL, 1)
	for s: float in [-1.0, 1.0]:
		k.tube(PackedVector3Array([Vector3(s * 0.36, 3.05, -1.2), Vector3(s * 0.36, 3.34, -1.2), Vector3(s * 0.36, 3.34, 3.8), Vector3(s * 0.36, 3.05, 3.8)]), 0.018, 5, STEEL)
		k.tube(PackedVector3Array([Vector3(s * 0.20, 1.15, z1 - 0.02), Vector3(s * 0.20, 3.10, z1 - 0.16)]), 0.018, 5, STEEL)         # ladder
	for j in 7:
		k.tube(PackedVector3Array([Vector3(-0.20, 1.35 + j * 0.26, z1 - 0.04), Vector3(0.20, 1.35 + j * 0.26, z1 - 0.04)]), 0.013, 4, STEEL)
	k.kind = MeshKit.M_SIGN
	for s: float in [-1.0, 1.0]:                                   # hazard diamonds and a red band, laid just off the shell
		k.quad(Vector3(s * 1.215, 1.92, 0.4), Vector3(s * 1.215, 1.92, 3.4), Vector3(s * 1.215, 2.40, 3.4), Vector3(s * 1.215, 2.40, 0.4), Vector3(s, 0, 0), RED)

static func _bucket(k: MeshKit, col: Color, z0: float, z1: float) -> void:
	k.kind = MeshKit.M_PAINT
	var top := 2.62
	for s: float in [-1.0, 1.0]:
		var o := Vector3(s, -0.10, 0).normalized()
		k.quad(Vector3(s * 1.10, 1.18, z0 + 0.1), Vector3(s * 1.10, 1.18, z1), Vector3(s * 1.23, top, z1), Vector3(s * 1.23, top, z0 + 0.1), o, col)
		k.quad(Vector3(s * 1.05, 1.24, z0 + 0.1), Vector3(s * 1.05, 1.24, z1), Vector3(s * 1.18, top, z1), Vector3(s * 1.18, top, z0 + 0.1), -o, col.darkened(0.45))
		k.bevel_box(Vector3(s * 1.21, top, (z0 + z1) * 0.5), Vector3(0.13, 0.12, z1 - z0 - 0.05), 0.03, col.darkened(0.12))
		for j in 7:                                                # ribs
			var z := z0 + 0.35 + j * 0.92
			k.quad(Vector3(s * 1.16, 1.16, z - 0.05), Vector3(s * 1.16, 1.16, z + 0.05), Vector3(s * 1.275, top, z + 0.05), Vector3(s * 1.275, top, z - 0.05), o, col.darkened(0.18))
			for e: float in [-0.05, 0.05]:
				k.quad(Vector3(s * 1.10, 1.16, z + e), Vector3(s * 1.16, 1.16, z + e), Vector3(s * 1.275, top, z + e), Vector3(s * 1.21, top, z + e), Vector3(0, 0, signf(e)), col.darkened(0.25))
	k.quad(Vector3(-1.08, 1.24, z0 + 0.1), Vector3(1.08, 1.24, z0 + 0.1), Vector3(1.08, 1.24, z1), Vector3(-1.08, 1.24, z1), Vector3.UP, col.darkened(0.5))
	k.quad(Vector3(-1.10, 1.16, z0 + 0.1), Vector3(1.10, 1.16, z0 + 0.1), Vector3(1.23, top + 0.35, z0 + 0.1), Vector3(-1.23, top + 0.35, z0 + 0.1), Vector3.FORWARD, col)
	k.quad(Vector3(-1.10, 1.16, z0 + 0.14), Vector3(1.10, 1.16, z0 + 0.14), Vector3(1.23, top + 0.35, z0 + 0.14), Vector3(-1.23, top + 0.35, z0 + 0.14), Vector3.BACK, col.darkened(0.4))
	k.bevel_box(Vector3(0, top + 0.38, z0 - 0.45), Vector3(2.44, 0.07, 1.25), 0.02, col.darkened(0.12))            # canopy over the cab
	k.box(Vector3(0, 1.88, z1), Vector3(2.36, 1.42, 0.07), col.darkened(0.06))                                     # tail gate with ribs
	for x: float in [-1.05, -0.35, 0.35, 1.05]:
		k.box(Vector3(x, 1.88, z1 + 0.06), Vector3(0.10, 1.40, 0.07), col.darkened(0.22))
	k.kind = MeshKit.M_STEEL
	k.tube(PackedVector3Array([Vector3(-1.25, top + 0.02, z1 + 0.05), Vector3(1.25, top + 0.02, z1 + 0.05)]), 0.045, 8, STEEL)
	k.lathe(Vector3(0, 0.95, z0 + 0.25), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.11, 0.0), Vector2(0.11, 1.0), Vector2(0.0, 1.0)]), 10, STEEL, 1)

# The tipper's load: a heap of crushed stone.
static func heap(k: MeshKit, z0: float, z1: float) -> void:
	k.kind = MeshKit.M_CONCRETE
	var nx := 6
	var nz := 14
	var at := func(i: int, j: int) -> Vector3:
		var u := float(i) / nx * 2.0 - 1.0
		var v := float(j) / nz * 2.0 - 1.0
		var h := (1.0 - u * u * 0.75) * (1.0 - pow(absf(v), 3.0) * 0.8)
		return Vector3(u * 1.15, 2.25 + 0.62 * h + 0.05 * sin(i * 2.7 + j * 1.9), lerpf(z0 + 0.18, z1 - 0.08, float(j) / nz))
	for j in nz:
		for i in nx:
			var a: Vector3 = at.call(i, j)
			var b: Vector3 = at.call(i + 1, j)
			var c: Vector3 = at.call(i + 1, j + 1)
			var d: Vector3 = at.call(i, j + 1)
			var nrm := (d - a).cross(b - a).normalized()
			if nrm.y < 0.0:
				nrm = -nrm
			k.quad(a, b, c, d, nrm, Color("8d8a84") if (i * 3 + j) % 4 != 0 else Color("7b7770"))

# [text, position, metres per font unit, colour, turn] of the words on each body.
static func words(kind: String, z1: float) -> Array:
	var z := z1 + 0.055
	match kind:
		"box":
			return [["HORN OK PLEASE", Vector3(0, 3.42, z), 0.0036, Color("8c1d1a"), 0.0], ["SAFE DRIVE SAVE LIFE", Vector3(0, 1.42, z), 0.0024, Color("1f3a5c"), 0.0],
				["GOODS CARRIER", Vector3(1.245, 2.6, 1.3), 0.010, Color("8c1d1a"), PI * 0.5], ["GOODS CARRIER", Vector3(-1.245, 2.6, 1.3), 0.010, Color("8c1d1a"), -PI * 0.5]]
		"reefer":
			return [["HORN OK PLEASE", Vector3(0, 3.42, z), 0.0036, Color("14507a"), 0.0], ["REFRIGERATED", Vector3(1.245, 2.95, 1.3), 0.010, Color("14507a"), PI * 0.5],
				["REFRIGERATED", Vector3(-1.245, 2.95, 1.3), 0.010, Color("14507a"), -PI * 0.5]]
		"container":
			return [["IBTU 000000 0", Vector3(0.6, 3.45, z), 0.0026, Color("f3efe2"), 0.0], ["IBTU 000000 0", Vector3(1.245, 3.45, 3.6), 0.0042, Color("f3efe2"), PI * 0.5],
				["IBTU 000000 0", Vector3(-1.245, 3.45, 3.6), 0.0042, Color("f3efe2"), -PI * 0.5]]
		"tanker":
			return [["HIGHLY INFLAMMABLE", Vector3(1.23, 2.16, 1.9), 0.0052, Color("fff6e0"), PI * 0.5], ["HIGHLY INFLAMMABLE", Vector3(-1.23, 2.16, 1.9), 0.0052, Color("fff6e0"), -PI * 0.5],
				["KEEP DISTANCE", Vector3(0, 1.30, z1 + 0.02), 0.0030, Color("b81a14"), 0.0]]
		"tipper":
			return [["HORN OK PLEASE", Vector3(0, 2.18, z1 + 0.10), 0.0036, Color("8c1d1a"), 0.0], ["KEEP DISTANCE", Vector3(0, 1.55, z1 + 0.10), 0.0034, Color("26292b"), 0.0]]
	return []
