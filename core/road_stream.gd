extends Node3D
# Keeps the 250 m cells around the truck loaded and everything else out of memory. A worker thread builds the
# arrays for a cell (road_mesh.gd, no GPU calls); this node turns finished arrays into meshes on the main thread, a
# few milliseconds per frame at most, and frees cells that fall outside the ring. The whole map is never in the
# scene at once: with ring 2 that is a 5 x 5 block of cells, about 1.25 km across.

const RoadMap = preload("res://core/road_map.gd")
const RoadMesh = preload("res://core/road_mesh.gd")
const RoadMat = preload("res://core/road_mat.gd")
const Collision = preload("res://core/collision.gd")
const PropModels = preload("res://core/prop_models.gd")

var map: RoadMap
var world: Collision
var mats := RoadMat.new()
var ring := 2
var budget_ms := 4.0                  # most main-thread time spent turning finished cells into meshes, per frame
var max_jobs := 3                     # cells being built by worker threads at the same moment
var threaded := true
var loaded := {}                      # Vector2i -> Node3D
var cell_boxes := {}                  # Vector2i -> Array of collision box ids
var jobs := {}                        # Vector2i -> task id
var results := {}                     # Vector2i -> build result, filled by workers under `mutex`
var mutex := Mutex.new()
var stats := {"built": 0, "freed": 0, "max_apply_ms": 0.0, "apply_ms_total": 0.0, "worker_ms_total": 0.0, "max_worker_ms": 0.0}
var tree_meshes: Array = []           # three species, see prop_models.gd; one is used for a whole cell
var pole_mesh: ArrayMesh
var tree_mat: StandardMaterial3D
var sites = null                      # core/road_sites.gd: the depots, fuel station and toll gantries streamed with the cells

func setup(map_in: RoadMap, world_in: Collision) -> void:
	map = map_in
	world = world_in
	tree_meshes = PropModels.trees()
	pole_mesh = _make_pole()
	tree_mat = mats.vertex(true)

# ---------------------------------------------------------------- cell selection
func cells_around(center: Vector2, r: int) -> Array:
	var c := map.cell_of(center.x, center.y)
	var out: Array = []
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			out.append(Vector2i(c.x + dx, c.y + dz))
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - c).length_squared() < (b - c).length_squared())
	return out

# The tree species for a whole cell (index into tree_meshes): about two cells in three get the round shade tree, one
# in six the umbrella tree and one in six coconut palms. One species per cell, picked from the cell's position, so a
# 250 m patch reads as a grove instead of a mixed bag, and the cell stays a single draw call.
static func species_for(k: Vector2i) -> int:
	var h := absi((k.x * 73856093) ^ (k.y * 19349663)) % 6
	return 0 if h < 4 else h - 3

func cheb(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))

# True once every cell within `r` of the centre is in the scene.
func ready_within(center: Vector2, r: int) -> bool:
	for k in cells_around(center, r):
		if not loaded.has(k):
			return false
	return true

# ---------------------------------------------------------------- per-frame update
func update(center: Vector2) -> void:
	var here := map.cell_of(center.x, center.y)
	for k in cells_around(center, ring):
		if loaded.has(k) or jobs.has(k):
			continue
		if jobs.size() >= max_jobs:
			break
		_start(k)
	_collect()
	for k in loaded.keys():
		if cheb(k, here) > ring + 1:
			_free(k)

func _start(k: Vector2i) -> void:
	if threaded:
		jobs[k] = WorkerThreadPool.add_task(_work.bind(k), false, "road cell %d,%d" % [k.x, k.y])
	else:
		jobs[k] = -1
		_work(k)

func _work(k: Vector2i) -> void:
	var t0 := Time.get_ticks_usec()
	var r := RoadMesh.build_cell(map, k.x, k.y)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	mutex.lock()
	results[k] = r
	stats["worker_ms_total"] += ms
	stats["max_worker_ms"] = maxf(stats["max_worker_ms"], ms)
	mutex.unlock()

# Applies finished cells, always at least one, then as many as fit the time budget.
func _collect() -> void:
	var t0 := Time.get_ticks_usec()
	var applied := 0
	for k in jobs.keys():
		var id: int = jobs[k]
		if id >= 0 and not WorkerThreadPool.is_task_completed(id):
			continue
		if applied > 0 and float(Time.get_ticks_usec() - t0) / 1000.0 > budget_ms:
			break
		if id >= 0:
			WorkerThreadPool.wait_for_task_completion(id)
		jobs.erase(k)
		mutex.lock()
		var r: Dictionary = results.get(k, {})
		results.erase(k)
		mutex.unlock()
		if not r.is_empty():
			_apply(r)
			applied += 1
	if applied > 0:
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		stats["apply_ms_total"] += ms
		stats["max_apply_ms"] = maxf(stats["max_apply_ms"], ms)

# Builds every cell within `r` of the centre right now, on this thread. For spawning and for tests.
func load_now(center: Vector2, r: int) -> void:
	for k in cells_around(center, r):
		if loaded.has(k):
			continue
		if jobs.has(k):
			WorkerThreadPool.wait_for_task_completion(jobs[k])
			jobs.erase(k)
			mutex.lock()
			results.erase(k)
			mutex.unlock()
		_apply(RoadMesh.build_cell(map, k.x, k.y))

func unload_all() -> void:
	for k in jobs.keys():
		if int(jobs[k]) >= 0:
			WorkerThreadPool.wait_for_task_completion(jobs[k])
	jobs.clear()
	results.clear()
	for k in loaded.keys():
		_free(k)

# ---------------------------------------------------------------- main-thread instantiation
func _apply(r: Dictionary) -> void:
	var k: Vector2i = r["key"]
	if loaded.has(k):
		return
	var root := Node3D.new()
	root.name = "cell_%d_%d" % [k.x, k.y]
	add_child(root)
	var mesh := ArrayMesh.new()
	var soups: Dictionary = r["soups"]
	var names: Array = soups.keys()
	names.sort()
	for name: String in names:
		var s: RoadMesh.Soup = soups[name]
		if s.i.size() < 3:
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s.arrays())
		var mat: StandardMaterial3D
		if name.begins_with("road|"):
			mat = mats.road(name.substr(5))
		else:
			mat = mats.vertex(name == "terrain")
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	_add_trees(root, k)
	_add_poles(root, k)
	_add_signs(root, k)
	_add_closures(root, k)
	_add_labels(root, k)
	var ids: Array = []
	for b in r["obbs"]:
		world.add_obb(b["id"], b["cx"], b["cz"], b["hx"], b["hz"], b["yaw"], b["y0"], b["y1"])
		ids.append(b["id"])
	if sites != null:
		ids.append_array(sites.populate(root, k, world))          # depots, fuel station, toll gantries: built and freed with the cell
	cell_boxes[k] = ids
	loaded[k] = root
	stats["built"] += 1

func _free(k: Vector2i) -> void:
	for id in cell_boxes.get(k, []):
		world.remove_box(id)
	cell_boxes.erase(k)
	var n: Node3D = loaded.get(k)
	if n != null:
		n.queue_free()
	loaded.erase(k)
	stats["freed"] += 1

func _add_trees(root: Node3D, k: Vector2i) -> void:
	var idx := _outside_sites(map.cell_slot(k, "trees"), 5, true)
	if idx.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = tree_meshes[species_for(k)]
	mm.instance_count = idx.size()
	for n in idx.size():
		var t := idx[n] * 5
		var sc := map.trees[t + 3]
		var variant := int(map.trees[t + 4])
		var basis := Basis(Vector3.UP, float(idx[n]) * 2.399) * Basis.from_scale(Vector3(sc, sc * (0.9 + 0.1 * variant), sc))
		mm.set_instance_transform(n, Transform3D(basis, Vector3(map.trees[t], map.trees[t + 1], map.trees[t + 2])))
		mm.set_instance_color(n, [Color(0.95, 1.0, 0.9), Color(0.8, 0.9, 0.6), Color(1.0, 0.9, 0.8)][variant % 3])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = tree_mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(inst)

# The indices of `idx` whose tree or pole is not inside a site (see core/road_sites.gd). Trees are stored five numbers
# apiece in map.trees, poles as one Vector3 each in map.poles.
func _outside_sites(idx: PackedInt32Array, stride: int, is_tree: bool) -> PackedInt32Array:
	if sites == null:
		return idx
	var out := PackedInt32Array()
	for i in idx:
		var x: float
		var z: float
		if is_tree:
			x = map.trees[int(i) * stride]
			z = map.trees[int(i) * stride + 2]
		else:
			x = map.poles[int(i)].x
			z = map.poles[int(i)].z
		if not sites.keeps_out(x, z):
			out.append(i)
	return out

func _add_poles(root: Node3D, k: Vector2i) -> void:
	var idx := _outside_sites(map.cell_slot(k, "poles"), 1, false)
	if idx.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = pole_mesh
	mm.instance_count = idx.size()
	for n in idx.size():
		mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, float(idx[n]) * 1.7), map.poles[idx[n]]))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = tree_mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(inst)

func _add_signs(root: Node3D, k: Vector2i) -> void:
	for si in map.cell_slot(k, "signs"):
		root.add_child(make_sign(map.signs[si], mats))

func _add_closures(root: Node3D, k: Vector2i) -> void:
	for ci in map.cell_slot(k, "closures"):
		var c: Dictionary = map.closures[ci]
		var p: Array = c["pos"]
		var d: Array = c["dir"]
		var n := Node3D.new()
		n.position = Vector3(float(p[0]) + float(d[0]) * 1.5, float(p[1]), float(p[2]) + float(d[1]) * 1.5)
		n.rotation.y = atan2(float(d[0]), float(d[1]))
		root.add_child(n)
		var hw := float(c["half_w"])
		for i in 4:
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(hw * 0.5, 0.3, 0.18)
			bm.material = mats.plain("d8d8d0" if i % 2 == 0 else "c02818")
			bar.mesh = bm
			bar.position = Vector3(-hw * 0.75 + i * hw * 0.5, 1.0, 0)
			n.add_child(bar)
		for sx in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(0.14, 1.3, 0.14)
			pm.material = mats.plain("d8d8d0")
			post.mesh = pm
			post.position = Vector3(sx * hw, 0.65, 0)
			n.add_child(post)
		var board := make_sign({"kind": "board", "pos": [0.0, 1.0 + 1.2, 0.0], "base_y": 1.0, "face": [0.0, -1.0],      # faces the approaching truck
			"lines": ["ROAD CLOSED", "END OF PILOT MAP" if str(c["why"]).begins_with("cut") else "ROAD ENDS"], "w": 2.4, "h": 0.9, "post_h": 1.2}, mats)
		board.position = Vector3(0, 0, 0.3)
		n.add_child(board)

# The dhaba's name on the hall's front wall.
func _add_labels(root: Node3D, k: Vector2i) -> void:
	for bi in map.cell_slot(k, "buildings"):
		var b: Dictionary = map.buildings[bi]
		if b["kind"] != "dhaba_hall":
			continue
		var c: Array = b["centre"]
		var a := float(b["yaw_en"])
		var ev := Vector2(-sin(a), -cos(a))
		var hz := float(b["half"][1])
		var l := Label3D.new()
		l.text = str(map.facility.get("name", ""))
		l.font_size = 64
		l.pixel_size = 0.022
		l.shaded = false
		l.double_sided = false
		l.modulate = Color(0.25, 0.08, 0.05)
		l.position = Vector3(float(c[0]) - ev.x * (hz + 0.06), float(b["base"]) + float(b["height"]) * 0.62, float(c[1]) - ev.y * (hz + 0.06))
		l.rotation.y = atan2(-ev.x, -ev.y)
		root.add_child(l)

# ---------------------------------------------------------------- shared builders
static func make_sign(sg: Dictionary, m: RoadMat) -> Node3D:
	var root := Node3D.new()
	var p: Array = sg["pos"]
	var f: Array = sg["face"]
	var w := float(sg["w"])
	var h := float(sg["h"])
	var post_h := float(sg["post_h"])
	root.position = Vector3(float(p[0]), float(sg["base_y"]), float(p[2]))
	root.rotation.y = atan2(float(f[0]), float(f[1]))
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.12, post_h, 0.12)
	pm.material = m.plain("6d7378")
	post.mesh = pm
	post.position = Vector3(0, post_h * 0.5, -0.1)
	root.add_child(post)
	var lines: Array = sg["lines"]
	var kind: String = sg["kind"]
	var face_col := "0c5f3a"
	var text_col := Color(0.97, 0.97, 0.92)
	if kind == "marker":
		face_col = "1c4f9c"
	elif kind == "speed":
		face_col = "f4f4ee"
		text_col = Color(0.05, 0.05, 0.05)
	elif lines.size() >= 3:
		face_col = "1c4f9c"
	var panel := MeshInstance3D.new()
	if kind == "speed":
		var ring := CylinderMesh.new()
		ring.top_radius = w * 0.5
		ring.bottom_radius = w * 0.5
		ring.height = 0.05
		ring.radial_segments = 20
		ring.material = m.plain("c42222")
		panel.mesh = ring
		panel.rotation.x = PI * 0.5
		panel.position = Vector3(0, post_h, 0)
		root.add_child(panel)
		var disc := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = w * 0.4
		dm.bottom_radius = w * 0.4
		dm.height = 0.06
		dm.radial_segments = 20
		dm.material = m.plain(face_col)
		disc.mesh = dm
		disc.rotation.x = PI * 0.5
		disc.position = Vector3(0, post_h, 0.012)
		root.add_child(disc)
	else:
		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, 0.06)
		bm.material = m.plain(face_col)
		panel.mesh = bm
		panel.position = Vector3(0, post_h, 0)
		root.add_child(panel)
	var longest := 1
	for ln in lines:
		longest = maxi(longest, str(ln).length())
	var px := minf(0.9 * w / (longest * 34.0), h / (lines.size() * 62.0 + 8.0))
	for i in lines.size():
		var l := Label3D.new()
		l.text = str(lines[i])
		l.font_size = 48
		l.pixel_size = px
		l.shaded = false
		l.double_sided = false
		l.modulate = text_col
		var step := h / lines.size()
		l.position = Vector3(0, post_h + h * 0.5 - step * (i + 0.5), 0.045)
		root.add_child(l)
	return root

static func _prism(s: RoadMesh.Soup, base: Vector3, r: float, height: float, sides: int, col: Color) -> void:
	var top := Vector3(0, height, 0)
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var p0 := base + Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1 := base + Vector3(cos(a1) * r, 0, sin(a1) * r)
		var out := Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5))
		s.quad(p0, p1, p1 + top, p0 + top, out, col)


static func _make_pole() -> ArrayMesh:
	var s := RoadMesh.Soup.new()
	_prism(s, Vector3.ZERO, 0.1, 8.0, 4, Color(0.5, 0.48, 0.44))
	var arm := Vector3(0, 7.4, 0)
	for k in 2:
		var sx := -1.0 if k == 0 else 1.0
		var a := arm + Vector3(sx * 0.9, 0, 0)
		s.quad(a + Vector3(-0.05, 0, -0.05), a + Vector3(0.05, 0, -0.05), a + Vector3(0.05, 0.1, 0.05), a + Vector3(-0.05, 0.1, 0.05), Vector3.UP, Color(0.35, 0.35, 0.36))
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s.arrays())
	return m
