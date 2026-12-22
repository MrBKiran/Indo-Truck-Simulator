extends RefCounted
# All geometry is original. Fixed objects are grouped by mesh, material and size.
# The collision world is built here from the same numbers as the scenery, so what you see is what you hit.
const Collision = preload("res://core/collision.gd")
const TruckModel = preload("res://core/truck_model.gd")
const PropModels = preload("res://core/prop_models.gd")
const TrafficModels = preload("res://core/traffic_models.gd")
const MeshKit = preload("res://core/mesh_kit.gd")
const Look = preload("res://core/look.gd")
const Plants = preload("res://core/plants.gd")
const PlantField = preload("res://core/plant_field.gd")
const RoadStream = preload("res://core/road_stream.gd")
const SkyRig = preload("res://core/sky_rig.gd")
const Horizon = preload("res://core/horizon.gd")
var tree_spots: Array = []          # [position, species] pairs gathered while the yard is laid out
var kits := {}                      # strip of yard -> MeshKit while the yard is being built
var light: Array = []               # sun, environment and sky material, for core/sky_rig.gd
var horizon := {}
var field: Node3D                   # the detailed trees and grass near the camera
var root: Node3D
var wheels: Array[Node3D] = []
var truck_scale := 1.0               # size and tyre radius of the truck as drawn
var tyre_r := 0.51
var freight: Node3D
var body: Node3D                    # chassis, cab and load; pitches, rolls and settles. Wheels stay level.
var world := Collision.new()
var cones: Array = []               # {"id", "x", "z"}: soft obstacles drawn as one MultiMesh
var cone_mm: MultiMesh
var cone_down: Array[bool] = []     # true for cones drawn lying down (also readable without a renderer)

# Fixed objects are gathered into one textured mesh per 62 m of yard, so that parts out of view are not drawn.
func part(z: float, kind := MeshKit.M_PLASTER) -> MeshKit:
	var key := floori(z / 62.0)
	if not kits.has(key):
		kits[key] = MeshKit.new()
	kits[key].kind = kind
	return kits[key]

func cube(p: Vector3, size: Vector3, col: String, kind := MeshKit.M_PLASTER) -> void:
	part(p.z, kind).box(p, size, Color(col))

func bake() -> void:
	for key: int in kits:
		show_mesh(kits[key].to_mesh(Look.solid()))
	kits.clear()

func show_mesh(mesh: Mesh, at := Vector3.ZERO, yaw := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	root.add_child(mi)
	mi.position = at
	mi.rotation.y = yaw
	return mi

func signboard(parent: Node3D, p: Vector3, words: String, unit: float, back := false) -> void:
	var l := Label3D.new()
	l.font_size = 48
	l.pixel_size = unit
	l.text = words
	l.outline_size = 0
	l.modulate = Color("fff5ce")
	l.shaded = false
	l.double_sided = false
	parent.add_child(l)
	l.position = p
	if back:
		l.rotation.y = PI

func build(parent: Node3D) -> Node3D:
	root = parent
	light = SkyRig.make_scene_light(root)
	horizon = Horizon.build(root, Look.region())
	_ground()
	for j in range(-24, 25):
		for side: float in [-1.0, 1.0]:
			cube(Vector3(side * 14.8, 0.17, j * 5.0), Vector3(0.45, 0.36, 4.98), "b8901f" if j % 2 else "2a2b2c", MeshKit.M_CONCRETE)
	for side: float in [-1.0, 1.0]:
		for j in 42:                                                       # crash rail on posts
			var z := -123.0 + 6.0 * j
			part(z, MeshKit.M_STEEL).box(Vector3(side * 14.8, 0.55, z), Vector3(0.09, 0.62, 0.12), Color("8d9194"))
			part(z).bevel_box(Vector3(side * 14.72, 0.78, z), Vector3(0.10, 0.28, 6.0), 0.03, Color("b4b8ba"))
		cube(Vector3(0, 1.1, side * 125.0), Vector3(32, 2.5, 0.48), "c9b795")
		cube(Vector3(0, 2.42, side * 125.0), Vector3(32.2, 0.16, 0.62), "b9b5aa", MeshKit.M_CONCRETE)
		for i in range(-5, 6):
			var z := i * 22.0
			var k := part(z, MeshKit.M_CONCRETE)                           # electricity poles
			k.cylinder(Vector3(side * 22.0, 5.0, z), 0.15, 10.4, 8, Color("a8a398"), 1, true)
			k.kind = MeshKit.M_STEEL
			k.box(Vector3(side * 22.0, 9.4, z), Vector3(2.2, 0.10, 0.10), Color("6d7275"))
			for x: float in [-1.0, 0.0, 1.0]:
				k.kind = MeshKit.M_PLASTER
				k.cylinder(Vector3(side * 22.0 + x, 9.56, z), 0.05, 0.22, 8, Color("8a4a34"), 1, true)
				if i < 5:
					k.kind = MeshKit.M_RUBBER
					k.tube(PackedVector3Array([Vector3(side * 22.0 + x, 9.66, z), Vector3(side * 22.0 + x, 9.15, z + 11.0), Vector3(side * 22.0 + x, 9.66, z + 22.0)]), 0.012, 3, Color("2a2a2a"))
			tree_spots.append([Vector3(side * 28.0, 0.0, z + 5.0), (i + 9 + (0 if side < 0.0 else 1)) % 4])
			if i % 3 == 0:
				_shed(side, z - 7.0)
			else:
				_container(side, z, i)
		var target := side * 104.0
		var col := "d99f1c" if side > 0.0 else "2f9a6c"
		for offset: float in [-1.0, 1.0]:
			cube(Vector3(-3.5 + offset * 3.5, 0.012, target), Vector3(0.19, 0.02, 18), col, MeshKit.M_SIGN)
			cube(Vector3(-3.5, 0.012, target + offset * 9.0), Vector3(7.18, 0.02, 0.18), col, MeshKit.M_SIGN)
			part(target, MeshKit.M_STEEL).cylinder(Vector3(-10.0 + offset * 2.9, 3.4, target - 10.0), 0.10, 6.8, 10, Color("a9adb0"), 1, true)
		part(target, MeshKit.M_SIGN).bevel_box(Vector3(-10.0, 6.55, target - 10.0), Vector3(6.5, 1.5, 0.16), 0.04, Color("0f5a3c"))
		signboard(root, Vector3(-10.0, 6.55, target - 9.9), "A    LOADING" if side > 0.0 else "B    RECEIVING", 0.014)
	for z: float in [48.0, -28.0, -76.0]:
		part(z, MeshKit.M_STEEL).cylinder(Vector3(-10, 2.6, z), 0.07, 5.2, 10, Color("a9adb0"), 1, true)
		part(z, MeshKit.M_SIGN).bevel_box(Vector3(-10, 4.9, z + 0.05), Vector3(5.0, 1.5, 0.10), 0.03, Color("0f5a3c"))
		signboard(root, Vector3(-10, 4.9, z + 0.12), "YARD   B" if z > 0 else ("SLOW" if z < -50 else "KEEP LEFT"), 0.014)
	plant_trees(tree_spots)
	build_props()
	bake()
	return make_truck()

# A godown beside the yard: plastered walls with piers, corrugated gable roof, two roller shutters towards the road.
func _shed(side: float, z: float) -> void:
	var x := side * 21.0
	var wall := Color("d8cbab") if side < 0.0 else Color("c4cbbf")
	var k := part(z)
	k.box(Vector3(x, 2.5, z), Vector3(9.5, 5.4, 12.0), wall)
	k.box(Vector3(x, 0.5, z), Vector3(9.56, 1.0, 12.06), Color("7a4a34") if side < 0.0 else Color("3b5f63"))
	k.prism_xy(PackedVector2Array([Vector2(x - 4.75, 5.15), Vector2(x, 6.75), Vector2(x + 4.75, 5.15)]), z - 6.0, z + 6.0, wall)
	for dz: float in [-6.0, 0.0, 6.0]:
		k.box(Vector3(x - side * 4.78, 2.5, z + dz * 0.985), Vector3(0.2, 5.4, 0.35), wall.darkened(0.12))
	k.kind = MeshKit.M_SHEET
	for s: float in [-1.0, 1.0]:
		k.quad(Vector3(x + s * 5.4, 5.05, z - 6.7), Vector3(x + s * 5.4, 5.05, z + 6.7), Vector3(x, 6.92, z + 6.7), Vector3(x, 6.92, z - 6.7), Vector3(s * 0.33, 1.0, 0), Color("93a4ab"))
		k.quad(Vector3(x + s * 5.4, 5.0, z - 6.7), Vector3(x + s * 5.4, 5.0, z + 6.7), Vector3(x, 6.87, z + 6.7), Vector3(x, 6.87, z - 6.7), Vector3(-s * 0.33, -1.0, 0), Color("5a666b"))
	for door: float in [-1.0, 1.0]:
		k.kind = MeshKit.M_SHUTTER
		k.box(Vector3(side * 16.22, 2.0, z + door * 2.9), Vector3(0.10, 4.0, 4.0), Color("8f999e") if door < 0.0 else Color("5d7f86"))
		k.kind = MeshKit.M_CONCRETE
		k.box(Vector3(side * 16.18, 4.12, z + door * 2.9), Vector3(0.24, 0.26, 4.5), Color("b9b5aa"))

# A shipping container: corrugated sides, corner posts and rails, door bars at its end.
func _container(side: float, z: float, i: int) -> void:
	var col := Color("9c4a2c") if i % 2 else Color("2c6a72")
	var x := side * 19.0
	var k := part(z, MeshKit.M_SHEET)
	k.box(Vector3(x, 1.25, z), Vector3(2.36, 2.44, 9.9), col)
	k.kind = MeshKit.M_PAINT
	for s: float in [-1.0, 1.0]:
		for e: float in [-1.0, 1.0]:
			k.box(Vector3(x + s * 1.18, 1.25, z + e * 4.95), Vector3(0.13, 2.60, 0.13), col.darkened(0.15))
			k.box(Vector3(x, 1.25 + s * 1.24, z + e * 4.95), Vector3(2.4, 0.13, 0.13), col.darkened(0.15))
			k.box(Vector3(x + s * 1.18, 1.25 + e * 1.24, z), Vector3(0.12, 0.13, 9.9), col.darkened(0.15))
	k.box(Vector3(x, 1.25, z + 4.97), Vector3(2.2, 2.3, 0.04), col)
	k.kind = MeshKit.M_STEEL
	for bar: float in [-0.8, -0.3, 0.3, 0.8]:
		k.tube(PackedVector3Array([Vector3(x + bar, 0.15, z + 5.03), Vector3(x + bar, 2.4, z + 5.03)]), 0.02, 6, Color("a9adb0"))

# Tarmac with a worn centre line, and the soil of the region beyond the kerbs.
func _ground() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q: Array in [[Vector3(-300, -0.13, -300), Vector3(300, -0.13, 300)]]:
		var n := 24
		for i in n:
			for j in n:
				var p := func(u: int, w: int) -> Vector3: return Vector3(lerpf(q[0].x, q[1].x, float(u) / n), -0.13, lerpf(q[0].z, q[1].z, float(w) / n))
				for v: Vector3 in [p.call(i, j), p.call(i + 1, j), p.call(i + 1, j + 1), p.call(i, j), p.call(i + 1, j + 1), p.call(i, j + 1)]:
					var near := clampf(1.0 - (absf(v.x) - 25.0) / 30.0, 0.0, 1.0)
					st.set_color(Color(near, 1.0, 0.0))
					st.set_normal(Vector3.UP)
					st.add_vertex(v)
	st.set_material(Look.ground())
	show_mesh(st.commit()).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 10:
		var z0 := -125.0 + 25.0 * j
		var z1 := z0 + 25.0
		for c: Array in [[-15.6, z0], [15.6, z0], [15.6, z1], [-15.6, z0], [15.6, z1], [-15.6, z1]]:
			st.set_uv(Vector2((15.6 - float(c[0])) / 31.2, (125.0 - float(c[1])) / 9.0))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(c[0], 0.0, c[1]))
	st.set_material(Look.road("two_way|15.60|15.60|15.20|15.20"))
	show_mesh(st.commit()).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Trees behind the sheds and grass along the kerbs: the same plants as the road's (core/plants.gd).
func plant_trees(spots: Array) -> void:
	var out := {"trees": {}, "ground": {}, "far": PackedFloat32Array()}
	for j in spots.size():
		var species: String = ["neem", "mango", "coconut", "peepal"][int(spots[j][1])]
		Plants._tree(out, species, spots[j][0], j * 2.4, 0.9 + 0.1 * float(j % 3), Color.WHITE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 48
	for j in 520:
		var side := -1.0 if j % 2 == 0 else 1.0
		var at := Vector3(side * rng.randf_range(15.9, 40.0), -0.14, rng.randf_range(-124.0, 124.0))
		if absf(at.x) > 15.9 and absf(at.x) < 26.5 and rng.randf() < 0.75:
			at.x = side * rng.randf_range(15.8, 16.1) if rng.randf() < 0.5 else side * rng.randf_range(26.8, 40.0)
		var species: String = ["grass_dry", "grass_dry", "grass_green", "scrub"][j % 4]
		var s := rng.randf_range(0.6, 1.1)
		Plants._row(out["ground"], species, Vector2i(floori(at.x / Plants.GROUND_BUCKET), floori(at.z / Plants.GROUND_BUCKET)), at, rng.randf() * TAU, s, s, Color.WHITE)
	field = PlantField.new()
	root.add_child(field)
	field.put(Vector2i.ZERO, out)
	var far := RoadStream.far_node(out["far"])
	if far != null:
		root.add_child(far)

func solid(id: String, x: float, z: float, hx: float, hz: float) -> void:
	world.add_box(id, x, z, hx, hz)

# Everything the truck can touch: kerbs, end walls, toll islands, barrels, a parked van, a pallet stack and
# a set of knock-down cones. All of it sits in the right half of the road or beside the lanes, so the left
# lane that the 35 s benchmark follows (x = -3.5) stays clear.
func build_props() -> void:
	for side in [-1, 1]:
		solid("kerb_%d" % side, side * 14.8, 0.0, 0.225, 125.0)
		solid("end_wall_%d" % side, 0.0, side * 125.0, 16.0, 0.24)
	# Toll plaza Y1 at z = 0 (fictional). The booth islands sit either side of the truck lane.
	# The booths, drums and canopy are one mesh from core/prop_models.gd; the collision boxes stay here.
	show_mesh(PropModels.toll_plaza())
	solid("toll_island_c", 0.0, 0.0, 0.9, 3.5)
	solid("toll_island_l", -8.2, 0.0, 0.9, 3.5)
	signboard(root, Vector3(-4.1, 7.34, 4.60), "TOLL PLAZA  Y1", 0.013)
	signboard(root, Vector3(-4.1, 7.34, -4.60), "TOLL PLAZA  Y1", 0.013, true)
	# Barrels, a parked van and a pallet stack: hard obstacles.
	for b in [[10.5, -55.0], [11.4, -55.0], [10.9, -56.1]]:
		var k := part(b[1], MeshKit.M_PAINT)
		k.lathe(Vector3(b[0], 0.0, b[1]), PackedVector2Array([Vector2(0.30, 0.0), Vector2(0.30, 0.32), Vector2(0.32, 0.34), Vector2(0.30, 0.36), Vector2(0.30, 0.64), Vector2(0.32, 0.66), Vector2(0.30, 0.68), Vector2(0.30, 0.98), Vector2(0.27, 0.99), Vector2(0.27, 0.96), Vector2(0.0, 0.96)]), 16, Color("2a567e"), 1)
		solid("barrel_%d_%d" % [int(b[0] * 10), int(b[1] * 10)], b[0], b[1], 0.32, 0.32)
	show_mesh(TrafficModels.build("van", 0)["body"], Vector3(9.5, 0.0, 20.0))
	solid("parked_van", 9.5, 20.0, 1.1, 2.5)
	for layer in 4:
		cube(Vector3(10.0, 0.10 + 0.46 * layer, -95.0), Vector3(2.4, 0.14, 2.4), "8a6a4a", MeshKit.M_PLANKS)
		if layer < 3:
			for a in 2:
				for c in 2:
					cube(Vector3(9.42 + 1.16 * a, 0.33 + 0.46 * layer, -95.58 + 1.16 * c), Vector3(1.08, 0.32, 1.08), "a58763", MeshKit.M_PLANKS)
	solid("pallet_stack", 10.0, -95.0, 1.2, 1.2)
	# Cones: a lane-closure taper at z = 50..70 and a gateway at z = -20.
	var spots: Array = []
	for i in 6:
		spots.append([7.0 - i * 1.1, 70.0 - i * 4.0])
	spots.append([4.5, -20.0])
	spots.append([8.5, -20.0])
	for i in spots.size():
		cones.append({"id": "cone_%02d" % i, "x": spots[i][0], "z": spots[i][1]})
	var ck := MeshKit.new()                  # origin half-way up, as sync_cones expects
	ck.kind = MeshKit.M_RUBBER
	ck.bevel_box(Vector3(0, -0.33, 0), Vector3(0.44, 0.04, 0.44), 0.015, Color("1d1d1e"))
	ck.kind = MeshKit.M_PAINT
	ck.lathe(Vector3(0, -0.32, 0), PackedVector2Array([Vector2(0.17, 0.0), Vector2(0.125, 0.25)]), 14, Color("d8531a"), 1)
	ck.lathe(Vector3(0, -0.32, 0), PackedVector2Array([Vector2(0.125, 0.25), Vector2(0.09, 0.42)]), 14, Color("e4e2da"), 1)
	ck.lathe(Vector3(0, -0.32, 0), PackedVector2Array([Vector2(0.09, 0.42), Vector2(0.035, 0.67), Vector2(0.0, 0.67)]), 14, Color("d8531a"), 1)
	var mesh := ck.to_mesh(Look.solid())
	cone_mm = MultiMesh.new()
	cone_mm.transform_format = MultiMesh.TRANSFORM_3D
	cone_mm.mesh = mesh
	cone_mm.instance_count = cones.size()
	var holder := MultiMeshInstance3D.new()
	holder.multimesh = cone_mm
	root.add_child(holder)
	reset_props()
	sync_cones([])

# Puts every knocked-over cone back in the collision world. Call before attaching a new or restored run.
func reset_props() -> void:
	for c in cones:
		if not world.has_box(c["id"]):
			world.add_box(c["id"], c["x"], c["z"], 0.22, 0.22, true)

# Draws cones upright, or lying down once they are in the knocked list. cone_down mirrors what is drawn.
func sync_cones(knocked: Array) -> void:
	cone_down.resize(cones.size())
	for i in cones.size():
		var c: Dictionary = cones[i]
		var p := Vector3(c["x"], 0.35, c["z"])
		var b := Basis.IDENTITY
		cone_down[i] = knocked.has(c["id"])
		if cone_down[i]:
			b = Basis(Vector3.UP, 0.7 * i) * Basis(Vector3.RIGHT, deg_to_rad(82.0))
			p.y = 0.2
		cone_mm.set_instance_transform(i, Transform3D(b, p))

# Cosmetic body motion from the vehicle model. Wheels stay on the road.
func set_pose(pitch: float, roll: float, sag: float) -> void:
	body.rotation.x = pitch
	body.rotation.z = roll
	body.position.y = -sag

# The truck is built by core/truck_model.gd: a cab-over-engine rigid truck with an open body and a tarpaulin load.
func make_truck(opts := {}) -> Node3D:
	var m: Dictionary = TruckModel.build(root, opts)
	truck_scale = float(m["scale"])
	tyre_r = float(m["tyre_r"])
	body = m["body"]
	wheels.assign(m["wheels"])
	freight = m["freight"]
	return m["root"]

