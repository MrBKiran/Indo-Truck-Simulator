extends SceneTree
# Look-pass tests: the procedural truck, the 3D cab, the trees, the toll plaza and the horizon backdrop. Headless:
#   Godot_v4.8-stable_win64_console.exe --headless --path <project> --script res://tests_look.gd
# Godot's headless run can read meshes back, so these check real geometry: triangle budgets, size envelopes, and that
# every triangle faces the way its stored normal says (no inside-out shapes). They cannot say whether something LOOKS
# right: that is what tools/shot.gd and tools/road_shot.gd screenshots are for, and a person has to look at those.

const MeshKit = preload("res://core/mesh_kit.gd")
const TruckModel = preload("res://core/truck_model.gd")
const CabInterior = preload("res://core/cab_interior.gd")
const PropModels = preload("res://core/prop_models.gd")
const Horizon = preload("res://core/horizon.gd")
const RoadStream = preload("res://core/road_stream.gd")
const Controls = preload("res://core/controls.gd")

var failures := 0
var checks := 0

func check(ok: bool, title: String) -> void:
	checks += 1
	if ok:
		print("PASS ", title)
	else:
		failures += 1
		printerr("FAIL ", title)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	test_mesh_kit()
	test_truck()
	await test_cab()
	test_trees()
	test_toll_plaza()
	test_horizon()
	await test_scenes()
	print(checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)

# ---------------------------------------------------------------- helpers
# Every mesh instance under `node`, with its transform relative to `node`.
func meshes_under(node: Node3D) -> Array:
	var out: Array = []
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		var t := Transform3D.IDENTITY
		var walk: Node = mi
		while walk != null and walk != node:
			if walk is Node3D:
				t = (walk as Node3D).transform * t
			walk = walk.get_parent()
		out.append({"mesh": mi.mesh, "xf": t})
	return out

func triangle_count(mesh: Mesh) -> int:
	var total := 0
	for s in mesh.get_surface_count():
		var idx: PackedInt32Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
		total += idx.size() / 3
	return total

# Triangles whose real front side points away from the stored normal. Godot draws a triangle (a, b, c) front-facing
# when (c - a) x (b - a) points toward the viewer; a triangle of zero area cannot face anywhere and is skipped.
func inside_out(mesh: Mesh) -> int:
	var bad := 0
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for t in idx.size() / 3:
			var a := idx[t * 3]
			var b := idx[t * 3 + 1]
			var c := idx[t * 3 + 2]
			var face := (v[c] - v[a]).cross(v[b] - v[a])
			if face.length() < 1e-7:
				continue
			if face.dot(nrm[a]) <= 0.0:
				bad += 1
	return bad

# The box around every vertex of the given meshes, in the space of `xf`.
func bounds_of(items: Array) -> AABB:
	var box := AABB()
	var first := true
	for it in items:
		var xf: Transform3D = it["xf"]
		var mesh: Mesh = it["mesh"]
		for s in mesh.get_surface_count():
			var v: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for p in v:
				var q := xf * p
				if first:
					box = AABB(q, Vector3.ZERO)
					first = false
				else:
					box = box.expand(q)
	return box

# ---------------------------------------------------------------- the mesh builder
func test_mesh_kit() -> void:
	var k := MeshKit.new()
	k.box(Vector3(1, 2, 3), Vector3(2, 1, 4), Color.RED)
	k.cylinder(Vector3(5, 0, 0), 0.5, 2.0, 8, Color.GREEN, 0, true)
	k.cylinder(Vector3(6, 0, 0), 0.5, 2.0, 8, Color.GREEN, 1, true)
	k.cylinder(Vector3(7, 0, 0), 0.5, 2.0, 8, Color.GREEN, 2, true)
	k.blob(Vector3(0, 5, 0), Vector3(1, 2, 1), 7, 3, Color.BLUE, 3, 0.15)
	k.prism_zy(PackedVector2Array([Vector2(0, 0), Vector2(0, 2), Vector2(2, 2.5), Vector2(3, 0)]), -1.0, 1.0, Color.WHITE)
	k.prism_xy(PackedVector2Array([Vector2(0, 0), Vector2(1, 2), Vector2(2, 0)]), -1.0, 1.0, Color.WHITE)
	k.arc_band(0.0, 0.0, 0.4, 0.6, -0.2, 0.2, 10.0, 170.0, 8, Color.BLACK)
	k.quad(Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 0, 0), Vector3.BACK, Color.RED)
	k.quad(Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 0, 0), Vector3.FORWARD, Color.RED)
	var mesh := k.to_mesh(MeshKit.material())
	check(triangle_count(mesh) == k.triangles() and k.triangles() > 100, "the builder keeps every triangle it was given (%d)" % k.triangles())
	check(inside_out(mesh) == 0, "no builder shape is inside-out (box, cylinders on all three axes, blob, prisms, arc band, quads either way round)")
	var lit := MeshKit.new()
	lit.box(Vector3.ZERO, Vector3.ONE, Color(1, 1, 1))
	lit.bake_light(Vector3(0, -1, 0), 0.5)
	var top := 0.0
	var bottom := 1.0
	for j in lit.c.size():
		if lit.n[j].y > 0.9:
			top = lit.c[j].r
		if lit.n[j].y < -0.9:
			bottom = lit.c[j].r
	check(top > 0.99 and absf(bottom - 0.5) < 0.01, "baked light: the top face is fully lit, the underside keeps only the ambient half")

# ---------------------------------------------------------------- the truck
func test_truck() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var m: Dictionary = TruckModel.build(holder)
	var truck: Node3D = m["root"]
	var wheels: Array = m["wheels"]
	check(wheels.size() == 4 and m["body"] is Node3D and m["freight"] is Node3D, "the truck model gives a body, a load and four wheels")
	var items := meshes_under(truck)
	var tris := 0
	var bad := 0
	for it in items:
		tris += triangle_count(it["mesh"])
		bad += inside_out(it["mesh"])
	check(items.size() <= 12, "the truck is at most 12 draw calls (%d)" % items.size())
	check(tris >= 2500 and tris <= 6000, "the truck stays within its triangle budget of 2,500 to 6,000 (%d)" % tris)
	check(bad == 0, "no truck triangle is inside-out")
	var body_items := meshes_under(m["body"])
	var box := bounds_of(body_items)
	check(box.size.z >= 8.5 and box.size.z <= 9.5, "the body is about nine metres long (%.2f m)" % box.size.z)
	check(box.size.x >= 2.4 and box.size.x <= 3.7, "the body, with its mirrors, is between 2.4 and 3.7 m wide (%.2f m)" % box.size.x)
	check(box.size.y >= 3.0 and box.size.y <= 4.3, "the truck stands 3.0 to 4.3 m tall (%.2f m)" % box.size.y)
	check(box.position.z >= -5.0 and box.end.z <= 5.0, "it stays within the 5 m half-length the physics assumes")
	# The cab faces -z: the front is where the lamps and grille are, so the cab must reach further forward than the load.
	var cab_front := box.position.z
	var hubs_ok := true
	var want := [Vector3(-1.01, 0.51, -2.6), Vector3(-1.01, 0.51, 2.4), Vector3(1.01, 0.51, -2.6), Vector3(1.01, 0.51, 2.4)]
	for j in 4:
		hubs_ok = hubs_ok and (wheels[j] as Node3D).position.distance_to(want[j]) < 0.02
	check(hubs_ok, "the four hubs sit where the physics expects (x +/-1.01, z -2.6 and +2.4, 0.51 m up)")
	var tyre_ok := true
	for w in wheels:
		var wb := bounds_of(meshes_under(w))
		tyre_ok = tyre_ok and absf(wb.size.y - 1.02) < 0.05 and absf(wb.size.z - 1.02) < 0.05
	check(tyre_ok, "every tyre is 1.02 m across, so it touches the road when the hub is 0.51 m up")
	# The back of the truck was a plain box in the first prototype. Count the distinct colours on its rear 0.5 m.
	var rear_colours := {}
	for it in body_items:
		var mesh: Mesh = it["mesh"]
		var xf: Transform3D = it["xf"]
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
			for j in v.size():
				if (xf * v[j]).z > box.end.z - 0.5:
					rear_colours[col[j].to_html(false)] = true
	check(rear_colours.size() >= 7, "the rear of the truck has seven or more distinct colours: tailboard, lamps, plate, mud flaps, bar (%d)" % rear_colours.size())
	check(cab_front < -4.0, "the cab reaches forward of z = -4 m, ahead of the load")
	holder.queue_free()

# ---------------------------------------------------------------- the 3D cab
func test_cab() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	var cab: Dictionary = CabInterior.build(cam)
	var cab_root: Node3D = cab["root"]
	check(cab_root.get_parent() == cam and not cab_root.visible, "the cab interior hangs on the camera and starts hidden")
	var items := meshes_under(cab_root)
	var tris := 0
	var bad := 0
	for it in items:
		tris += triangle_count(it["mesh"])
		bad += inside_out(it["mesh"])
	check(tris >= 1500 and tris <= 12000, "the cab interior is a sane size (%d triangles in %d meshes)" % [tris, items.size()])
	check(bad == 0, "no cab triangle is inside-out")
	var wheel: Node3D = cab["wheel"]
	CabInterior.set_wheel(wheel, 0.0)
	var rim: Node3D = wheel.get_child(0)
	var centre: float = rim.rotation.z
	CabInterior.set_wheel(wheel, 1.0)
	var right: float = rim.rotation.z
	CabInterior.set_wheel(wheel, -1.0)
	var left: float = rim.rotation.z
	check(absf(centre) < 1e-6 and absf(rad_to_deg(right) + 150.0) < 0.01 and absf(rad_to_deg(left) - 150.0) < 0.01, "full right lock turns the steering wheel 150 degrees clockwise, full left 150 degrees back")
	cam.queue_free()
	await process_frame

# ---------------------------------------------------------------- trees
func test_trees() -> void:
	var trees := PropModels.trees()
	check(trees.size() == 3, "there are three tree species: shade tree, umbrella tree, coconut palm")
	var heights := []
	var all_ok := true
	var tri_ok := true
	for t in trees:
		var mesh: Mesh = t
		var b := mesh.get_aabb()
		heights.append(b.size.y)
		all_ok = all_ok and inside_out(mesh) == 0 and b.position.y > -0.05 and b.position.y < 0.3
		tri_ok = tri_ok and triangle_count(mesh) >= 20 and triangle_count(mesh) <= 140
	check(all_ok, "every tree stands on the ground, and none is inside-out")
	check(tri_ok, "each tree is 20 to 140 triangles, so thousands of them stay cheap (%s)" % [", ".join(trees.map(func(m: Mesh) -> String: return str(triangle_count(m)))) ])
	check(heights[0] > 5.0 and heights[0] < 8.5 and heights[1] > 5.0 and heights[1] < 8.0 and heights[2] > 8.5 and heights[2] < 11.0, "the palm is the tallest tree, the shade tree and the umbrella tree about six to seven metres (%.1f / %.1f / %.1f m)" % [heights[0], heights[1], heights[2]])
	var counts := [0, 0, 0]
	for x in 20:
		for y in 20:
			counts[RoadStream.species_for(Vector2i(x, y))] += 1
	check(counts[0] > 200 and counts[1] > 30 and counts[2] > 30, "a 20 x 20 block of cells mixes all three species (%d / %d / %d)" % [counts[0], counts[1], counts[2]])
	check(RoadStream.species_for(Vector2i(-7, 12)) == RoadStream.species_for(Vector2i(-7, 12)) and RoadStream.species_for(Vector2i(-7, 12)) in [0, 1, 2], "a cell always gets the same species, also at negative coordinates")

# ---------------------------------------------------------------- the toll plaza
func test_toll_plaza() -> void:
	var mesh := PropModels.toll_plaza()
	var tris := triangle_count(mesh)
	check(tris >= 600 and tris <= 3000, "the toll plaza is one mesh of 600 to 3,000 triangles (%d)" % tris)
	check(inside_out(mesh) == 0, "no toll plaza triangle is inside-out")
	# art.gd registers a 0.9 m x 3.5 m collision box for each island. Anything under 3.6 m (the height of a cab) that
	# is not on an island would be something the truck can drive through. The flat apron and road stripes (under
	# 3 cm) are paint, not objects.
	var v: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var stray := 0
	for p in v:
		if p.y > 0.03 and p.y < 3.6:
			var inside := false
			for ix in PropModels.ISLAND_X:
				if absf(p.x - float(ix)) <= 0.905 and absf(p.z) <= 3.505:
					inside = true
			if not inside:
				stray += 1
	check(stray == 0, "everything under 3.6 m stands on an island, inside the part the truck cannot enter (%d stray vertices)" % stray)
	var b := mesh.get_aabb()
	check(b.end.y > 7.5 and b.end.y < 9.0, "the gantry reaches 7.5 to 9 m, well above the truck (%.1f m)" % b.end.y)

# ---------------------------------------------------------------- the horizon backdrop
func test_horizon() -> void:
	var low := 1000.0
	var high := 0.0
	for j in 720:
		var h := Horizon.hill_height(TAU * j / 720.0)
		low = minf(low, h)
		high = maxf(high, h)
	check(low >= 6.0 and high < 120.0, "the hills are always at least 6 m high and never more than 120 m (%.0f to %.0f m)" % [low, high])
	check(Horizon.HILL_R < 560.0 and Horizon.HILL_R > 520.0, "the hill ring sits inside the camera's 560 m far plane and beyond the 520 m fog (%.0f m)" % Horizon.HILL_R)
	var parent := Node3D.new()
	root.add_child(parent)
	var h := Horizon.build(parent)
	var items := meshes_under(h["root"])
	var tris := 0
	var bad := 0
	for it in items:
		tris += triangle_count(it["mesh"])
		bad += inside_out(it["mesh"])
	check(items.size() == 2 and tris < 2500, "the backdrop is two draw calls and under 2,500 triangles (%d meshes, %d triangles)" % [items.size(), tris])
	check(bad == 0, "no backdrop triangle is inside-out")
	Horizon.follow(h, Vector3(120.0, 5.0, -340.0), 640.0, 1.0)
	var r: Node3D = h["root"]
	check(r.position.is_equal_approx(Vector3(120.0, 640.0, -340.0)), "the backdrop follows the camera sideways and stays at ground height")
	parent.queue_free()

# ---------------------------------------------------------------- inside the two scenes
func key(scene, code: int) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = code
	scene._unhandled_key_input(e)

func test_scenes() -> void:
	Controls.install()
	var y = load("res://yard.tscn").instantiate()
	root.add_child(y)
	y.set_physics_process(false)
	y.set_process(false)
	await process_frame
	check(y.art.tree_spots.size() == 22, "the yard plants 22 trees from the shared species (%d)" % y.art.tree_spots.size())
	var cab_root: Node3D = y.cab3d["root"]
	check(cab_root.get_parent() == y.cam, "the yard's cab interior is on its camera")
	check(y.view == 0 and not cab_root.visible, "the yard opens in the chase view, where the cab interior is hidden")
	key(y, KEY_C)
	y.refresh(0.0)
	check(y.view == 1 and cab_root.visible, "C moves the yard to the driver's seat and shows the 3D cab")
	key(y, KEY_C)
	y.refresh(0.0)
	check(y.view == 2 and not cab_root.visible, "C once more goes overhead and hides the cab again")
	check(not y.hud.visible and y.hud_hint.visible and String(y.hud_hint.text).begins_with("H"), "the yard starts with its info panels hidden and a small H reminder")
	key(y, KEY_H)
	y.refresh(0.0)
	check(y.hud.visible and String(y.hud_hint.text).contains("Hide"), "H shows the yard's info panels")
	key(y, KEY_H)
	y.refresh(0.0)
	check(not y.hud.visible and String(y.hud_hint.text).contains("Show"), "H hides them again")
	y.start_test()
	y.refresh(0.0)
	check(y.running and y.hud.visible, "the 35 s test shows the panels while it runs, because its countdown is in them")
	y.queue_free()
	await process_frame
	var r = load("res://road.tscn").instantiate()
	root.add_child(r)
	r.set_physics_process(false)
	r.set_process(false)
	await process_frame
	r.refresh(0.0)
	check(r.view == 1, "the NH 48 scene opens in the driver's seat")
	check(r.cab3d["root"].get_parent() == r.cam and r.cab3d["root"].visible, "and the 3D cab is showing")
	check(r.horizon.has("root") and r.horizon["root"].get_parent() == r, "the backdrop is part of the road scene")
	check(not r.hud.visible and r.credit_label.visible, "the road starts with its info panels hidden, but the OpenStreetMap credit stays on screen")
	key(r, KEY_H)
	r.refresh(0.0)
	check(r.hud.visible and r.hud_on, "H shows the road's info panels")
	key(r, KEY_H)
	r.refresh(0.0)
	check(not r.hud.visible, "H hides them again")
	check(r.fps_label.get_parent() == r.hud and r.title_label.get_parent() == r.hud and r.controls.get_parent() == r.hud, "the title, FPS and controls lines are all inside the hidden group")
	check(r.perf_panel.get_parent() == r.overlay, "F3's frame-time panel is not in the group, so it still works with the panels hidden")
	check(r.stream.tree_meshes.size() == 3, "the road stream holds the three tree species")
	r.queue_free()
	await process_frame
