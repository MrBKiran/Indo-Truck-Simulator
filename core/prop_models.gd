extends RefCounted
# Shared low-polygon models for scenery, built with mesh_kit.gd: the trees of the Deccan plateau and the yard's
# toll plaza. Callers: core/road_stream.gd (the NH 48 road, one species per 250 m cell) and art.gd (the practice
# yard: trees and toll plaza).
# Each tree is about fifty triangles, so thousands can stand in the loaded cells. Colours are linear numbers, like
# the terrain's, and every mesh carries the per-vertex vertex-colour material from tree_material().

const MeshKit = preload("res://core/mesh_kit.gd")

const DOME := 0          # a broad round-crowned shade tree (neem or mango)
const UMBRELLA := 1      # a flat-topped umbrella tree (acacia, babul)
const PALM := 2          # a tall coconut palm with drooping fronds

static func tree_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	return m

# The three species, in the order of the constants above.
static func trees() -> Array:
	var mat := tree_material()
	var trunk := Color(0.30, 0.20, 0.12)
	var dome := MeshKit.new()
	dome.cylinder(Vector3(0, 1.3, 0), 0.22, 2.6, 5, trunk, 1, false)
	dome.blob(Vector3(0, 4.8, 0), Vector3(3.0, 2.3, 3.0), 7, 3, Color(0.12, 0.30, 0.10), 3, 0.15)
	dome.blob(Vector3(1.6, 4.2, 0.8), Vector3(2.0, 1.6, 2.0), 6, 3, Color(0.20, 0.40, 0.13), 5, 0.15)
	var umbrella := MeshKit.new()
	umbrella.cylinder(Vector3(0, 1.9, 0), 0.17, 3.8, 5, Color(0.26, 0.18, 0.11), 1, false)
	umbrella.blob(Vector3(0, 4.7, 0), Vector3(3.9, 1.1, 3.9), 8, 3, Color(0.22, 0.34, 0.11), 2, 0.12)
	umbrella.blob(Vector3(-0.6, 5.3, 0.4), Vector3(2.2, 0.7, 2.2), 6, 3, Color(0.28, 0.40, 0.13), 7, 0.12)
	var palm := MeshKit.new()
	palm.cylinder(Vector3(0, 4.3, 0), 0.16, 8.6, 6, Color(0.40, 0.31, 0.21), 1, false)
	for i in 8:
		var th := TAU * i / 8.0 + 0.2
		var d := Vector3(cos(th), 0.0, sin(th))
		var side := Vector3(-d.z, 0.0, d.x)
		var crown := Vector3(0, 8.7, 0)
		var mid := crown + d * 1.6 + Vector3(0, 0.3, 0)
		var tip := crown + d * 3.2 + Vector3(0, -0.9, 0)
		var green := Color(0.14, 0.34, 0.10) if i % 2 == 0 else Color(0.20, 0.40, 0.13)
		for face in [1.0, -1.0]:
			var up := Vector3(0, face, 0)
			palm.quad(crown - side * 0.12, crown + side * 0.12, mid + side * 0.32, mid - side * 0.32, up, green)
			palm.tri(mid - side * 0.32, mid + side * 0.32, tip, up, green)
	return [dome.to_mesh(mat), umbrella.to_mesh(mat), palm.to_mesh(mat)]

# ---------------------------------------------------------------- toll plaza Y1 (fictional)
# Two booth islands at x = 0 and x = -8.2 with a gantry over the lane between them, centred on z = 0. One mesh,
# one draw call, lit by the sun (colours are sRGB, through MeshKit.material). The solid footprint of each island is
# registered separately by art.gd (0.9 m half-width, 3.5 m half-length), and everything here below 3.6 m stays
# inside it (tests_look.gd checks this), so the truck cannot drive through a booth roof or a drum.
const ISLAND_X := [0.0, -8.2]
const GANTRY_X := -4.1                      # the middle of the lane between the islands
const BLUE := Color("20407a")
const YELLOW := Color("f0b323")
const SLATE := Color("2c333a")

static func toll_material() -> StandardMaterial3D:
	return MeshKit.material(0.85)

static func toll_plaza() -> ArrayMesh:
	var k := MeshKit.new()
	# A pale concrete apron under the whole plaza and white bars across both approaches.
	k.box(Vector3(GANTRY_X, 0.005, 0.0), Vector3(13.6, 0.02, 11.0), Color("8f969b"))
	for zc in [13.0, 14.2, 15.4, 16.6, -13.0, -14.2, -15.4, -16.6]:
		k.box(Vector3(GANTRY_X, 0.014, zc), Vector3(7.6, 0.02, 0.32), Color("f1efe2"))
	for ox in ISLAND_X:
		var x: float = ox
		_island(k, x)
	_gantry(k)
	return k.to_mesh(toll_material())

static func _island(k: MeshKit, x: float) -> void:
	var concrete := Color("a3a9a1")
	k.box(Vector3(x, 0.14, 0.0), Vector3(1.8, 0.28, 7.0), concrete)
	# Black and yellow painted kerb along both long edges.
	for s in [-1.0, 1.0]:
		var side: float = s
		for j in 14:
			var col := Color("e9b52a") if j % 2 == 0 else Color("23282d")
			k.box(Vector3(x + side * 0.84, 0.285, -3.25 + 0.5 * j), Vector3(0.1, 0.02, 0.5), col)
	# Crash drums on both ends: yellow barrels with a black band and a reflective top.
	for zc in [-3.0, 3.0]:
		k.cylinder(Vector3(x, 0.78, zc), 0.46, 1.0, 10, YELLOW, 1, true)
		k.cylinder(Vector3(x, 0.78, zc), 0.47, 0.22, 10, Color("23282d"), 1, false)
		k.cylinder(Vector3(x, 1.285, zc), 0.34, 0.02, 10, Color("e8433a"), 1, true)
	# The booth: cream walls, a teal plinth, glass and counters on both lane sides, a slate roof.
	var wall := Color("e6dcc2")
	var glass := Color("25414f")
	var glint := Color("5f8799")
	var frame := Color("2e3a42")
	k.box(Vector3(x, 1.55, 0.0), Vector3(1.4, 2.55, 2.6), wall)
	k.box(Vector3(x, 0.62, 0.0), Vector3(1.46, 0.68, 2.66), Color("1d7c80"))
	for s in [-1.0, 1.0]:
		var side: float = s
		var fx := x + side * 0.71
		var out := Vector3(side, 0.0, 0.0)
		k.quad(Vector3(fx, 1.5, -1.0), Vector3(fx, 2.5, -1.0), Vector3(fx, 2.5, 1.0), Vector3(fx, 1.5, 1.0), out, glass)
		k.quad(Vector3(fx + side * 0.004, 1.65, -0.8), Vector3(fx + side * 0.004, 2.3, -0.8), Vector3(fx + side * 0.004, 2.3, -0.25), Vector3(fx + side * 0.004, 1.65, -0.25), out, glint)
		k.box(Vector3(x + side * 0.74, 2.55, 0.0), Vector3(0.08, 0.1, 2.2), frame)
		k.box(Vector3(x + side * 0.74, 1.45, 0.0), Vector3(0.08, 0.1, 2.2), frame)
		k.box(Vector3(x + side * 0.74, 2.0, -1.05), Vector3(0.08, 1.1, 0.1), frame)
		k.box(Vector3(x + side * 0.74, 2.0, 1.05), Vector3(0.08, 1.1, 0.1), frame)
		k.box(Vector3(x + side * 0.74, 2.0, 0.0), Vector3(0.08, 1.1, 0.06), frame)
		k.box(Vector3(x + side * 0.78, 1.38, 0.0), Vector3(0.2, 0.07, 2.2), Color("c9cfc9"))
	for s in [-1.0, 1.0]:
		var zs: float = s
		var fz := zs * 1.31
		var outz := Vector3(0.0, 0.0, zs)
		k.quad(Vector3(x - 0.45, 1.5, fz), Vector3(x - 0.45, 2.4, fz), Vector3(x + 0.45, 2.4, fz), Vector3(x + 0.45, 1.5, fz), outz, glass)
	k.box(Vector3(x, 2.92, 0.0), Vector3(1.76, 0.14, 3.2), Color("39444d"))
	k.box(Vector3(x, 2.84, 0.0), Vector3(1.8, 0.06, 3.24), Color("e0782a"))
	k.box(Vector3(x + 0.2, 3.17, 0.4), Vector3(0.8, 0.36, 0.6), Color("b9c0c0"))
	k.cylinder(Vector3(x + 0.2, 3.37, 0.4), 0.2, 0.05, 8, Color("6b7378"), 1, true)
	k.blob(Vector3(x, 3.08, -1.45), Vector3(0.14, 0.14, 0.14), 6, 3, Color("39d46b"), 4, 0.0)
	k.blob(Vector3(x, 3.08, 1.45), Vector3(0.14, 0.14, 0.14), 6, 3, Color("d63b34"), 5, 0.0)

static func _gantry(k: MeshKit) -> void:
	var span := 11.2
	for ox in ISLAND_X:
		var x: float = ox
		for s in [-1.0, 1.0]:
			var zs: float = s
			k.box(Vector3(x, 3.9, zs * 2.15), Vector3(0.6, 7.2, 0.6), BLUE)
			k.box(Vector3(x, 0.88, zs * 2.15), Vector3(0.72, 1.2, 0.72), YELLOW)
			k.box(Vector3(x, 0.88, zs * 2.15), Vector3(0.74, 0.2, 0.74), Color("23282d"))
	for s in [-1.0, 1.0]:
		var zs: float = s
		k.box(Vector3(GANTRY_X, 7.5, zs * 2.15), Vector3(span, 1.0, 0.7), BLUE)
		k.box(Vector3(GANTRY_X, 6.98, zs * 2.15), Vector3(span, 0.12, 0.74), YELLOW)
		k.box(Vector3(GANTRY_X, 8.05, zs * 2.15), Vector3(span + 0.1, 0.1, 0.8), SLATE)
		# The sign panel hangs under the beam: cream frame, dark green board. art.gd writes the lettering on it.
		k.box(Vector3(GANTRY_X, 6.35, zs * 2.25), Vector3(5.6, 1.2, 0.1), Color("e9e3cf"))
		k.box(Vector3(GANTRY_X, 6.35, zs * 2.3), Vector3(5.4, 1.0, 0.14), Color("124f50"))
		for dx in [-2.4, 2.4]:
			k.box(Vector3(GANTRY_X + dx, 6.9, zs * 2.25), Vector3(0.1, 0.5, 0.1), SLATE)
	for xs in [-9.0, -7.1, -5.2, -3.3, -1.4, 0.5]:
		k.box(Vector3(xs, 7.6, 0.0), Vector3(0.25, 0.35, 4.3), SLATE)
		k.box(Vector3(xs, 7.4, 0.0), Vector3(0.12, 0.06, 3.6), Color("f4f6ef"))
	# Lane signal (green: pass) and a transponder reader, both hung from the beam at x = -3.3.
	k.box(Vector3(-3.3, 6.95, 0.0), Vector3(0.1, 0.9, 0.1), SLATE)
	k.box(Vector3(-3.3, 6.0, 0.0), Vector3(0.5, 1.0, 0.25), Color("1a1d21"))
	for s in [-1.0, 1.0]:
		var zs: float = s
		k.cylinder(Vector3(-3.3, 6.25, zs * 0.14), 0.16, 0.05, 10, Color("37d672"), 2, true)
		k.cylinder(Vector3(-3.3, 5.8, zs * 0.14), 0.16, 0.05, 10, Color("5b1f1f"), 2, true)
	k.box(Vector3(-3.3, 6.75, -1.3), Vector3(0.1, 0.6, 0.1), SLATE)
	k.box(Vector3(-3.3, 6.35, -1.3), Vector3(0.9, 0.32, 0.55), Color("2d3338"))
	k.box(Vector3(-3.3, 6.17, -1.3), Vector3(0.7, 0.04, 0.4), Color("3a8ee6"))
