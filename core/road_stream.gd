extends Node3D
# Keeps the 250 m cells around the truck loaded and everything else out of memory. A worker thread builds the
# arrays for a cell (road_mesh.gd, no GPU calls); this node turns finished arrays into meshes on the main thread, a
# few milliseconds per frame at most, and frees cells that fall outside the ring. The whole map is never in the
# scene at once: with ring 2 that is a 5 x 5 block of cells, about 1.25 km across.

const RoadMap = preload("res://core/road_map.gd")
const RoadMesh = preload("res://core/road_mesh.gd")
const RoadMat = preload("res://core/road_mat.gd")
const Collision = preload("res://core/collision.gd")
const Look = preload("res://core/look.gd")
const Plants = preload("res://core/plants.gd")
const PlantField = preload("res://core/plant_field.gd")
const MeshKit = preload("res://core/mesh_kit.gd")
const TownModels = preload("res://core/town_models.gd")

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
var region := {}                      # the part of India the land looks like (data/regions.json)
var field: PlantField                 # detailed trees and grass near the camera
static var far_quad: ArrayMesh               # one upright picture, for the trees beyond them
var pole_mesh: ArrayMesh
var sites = null                      # core/road_sites.gd: the depots, fuel station and toll gantries streamed with the cells

func setup(map_in: RoadMap, world_in: Collision) -> void:
	map = map_in
	world = world_in
	pole_mesh = _make_pole()
	far_quad = _make_quad()
	field = PlantField.new()
	add_child(field)
	set_region(Look.region_for_map(String(map.manifest.get("map_id", ""))))
	TownModels.warm()                         # built now, so that no frame of the drive has to wait for one

# Changes the look of the land. Cells already on screen are rebuilt by the caller (unload_all, then load_now).
func set_region(id: String) -> void:
	Look.set_region(id)
	region = Look.region()

# ---------------------------------------------------------------- cell selection
func cells_around(center: Vector2, r: int) -> Array:
	var c := map.cell_of(center.x, center.y)
	var out: Array = []
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if map.has_land(Vector2i(c.x + dx, c.y + dz)):
				out.append(Vector2i(c.x + dx, c.y + dz))
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - c).length_squared() < (b - c).length_squared())
	return out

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
		# The outermost ring is far away and is built one cell at a time, which leaves a small processor free to draw.
		if jobs.size() >= (max_jobs if cheb(k, here) < ring else 1):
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
	var r := RoadMesh.build_cell(map, k.x, k.y, region, sites)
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
		_apply(RoadMesh.build_cell(map, k.x, k.y, region, sites))

# Closing the scene waits for the cells still being built; their threads write into this node.
func _exit_tree() -> void:
	for k in jobs.keys():
		if int(jobs[k]) >= 0:
			WorkerThreadPool.wait_for_task_completion(jobs[k])
	jobs.clear()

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
		var mat: Material = Look.solid()
		if name.begins_with("road|"):
			mat = mats.road(name.substr(5))
		elif name == "junction":
			mat = Look.junction()
		elif name == "terrain" or name == "bank":
			mat = Look.ground()
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	_add_plants(root, k, r["plants"])
	_add_life(root, r.get("life", {}))
	_add_poles(root, k)
	_add_pylons(root, k)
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
	field.drop(k)
	stats["freed"] += 1

# The detailed plants go to the field round the camera; the distant pictures of all the cell's trees are one MultiMesh.
func _add_plants(root: Node3D, k: Vector2i, plants: Dictionary) -> void:
	if plants.is_empty():
		return
	field.put(k, plants)
	var inst := far_node(plants["far"])
	if inst != null:
		inst.custom_aabb = AABB(Vector3(k.x * map.cell_m - 12.0, plants["far"][7] - 60.0, k.y * map.cell_m - 12.0), Vector3(map.cell_m + 24.0, 120.0, map.cell_m + 24.0))
		root.add_child(inst)

# One MultiMesh of upright pictures from core/plants.gd rows (null when there are none). The yard uses it too.
static func far_node(rows: PackedFloat32Array) -> MultiMeshInstance3D:
	if rows.is_empty():
		return null
	if far_quad == null:
		far_quad = _make_quad()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = far_quad
	mm.instance_count = rows.size() / 20
	mm.buffer = rows
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = Look.far_trees()
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst

static func _make_quad() -> ArrayMesh:
	var s := RoadMesh.Soup.new()
	for q: Array in [[-0.5, 0.0], [-0.5, 1.0], [0.5, 1.0], [0.5, 0.0]]:
		s.vert(Vector3(q[0], q[1], 0.0), Vector3.BACK, Vector2(float(q[0]) + 0.5, 1.0 - float(q[1])), Color.WHITE)
	s.tri(0, 1, 2)
	s.tri(0, 2, 3)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s.arrays())
	return m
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

# People, cattle and parked vehicles in front of the houses and shops, one MultiMesh per kind; drawn only close by.
func _add_life(root: Node3D, life: Dictionary) -> void:
	for id: String in life:
		var rows: PackedFloat32Array = life[id]
		var part := id.split("|")
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = TownModels.life_mesh(part[0], int(part[1]))
		@warning_ignore("integer_division")
		mm.instance_count = rows.size() / 12
		mm.buffer = rows
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.visibility_range_end = 230.0                 # measured from the middle of the group, which spans one cell
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(inst)

func _add_poles(root: Node3D, k: Vector2i) -> void:
	var idx := _outside_sites(map.cell_slot(k, "poles"), 1, false)
	if idx.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = pole_mesh
	mm.instance_count = idx.size()
	for n in idx.size():
		mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, map.pole_yaw[idx[n]]), map.poles[idx[n]]))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = Look.solid()
	root.add_child(inst)
	_add_wires(root, idx)

# High-voltage lattice towers at their mapped positions, with six conductors and an earth wire back to the tower before.
func _add_pylons(root: Node3D, k: Vector2i) -> void:
	var idx := map.cell_slot(k, "pylons")
	if idx.is_empty():
		return
	if pylon_mesh == null:
		pylon_mesh = _make_pylon()
	var kit := MeshKit.new()
	kit.kind = MeshKit.M_STEEL
	for i in idx:
		var here := Transform3D(Basis(Vector3.UP, map.pylon_yaw[i]), map.pylon_at[i])
		var inst := MeshInstance3D.new()
		inst.mesh = pylon_mesh
		inst.transform = here
		inst.material_override = Look.solid()
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(inst)
		if map.pylon_wire[i] == 0:
			continue
		var last := Transform3D(Basis(Vector3.UP, map.pylon_yaw[i - 1]), map.pylon_at[i - 1])
		var sag := here.origin.distance_to(last.origin) * 0.028
		for w: Vector3 in PYLON_WIRES:
			var pts := PackedVector3Array()
			for s in 9:
				var t := s / 8.0
				pts.append((last * w).lerp(here * w, t) - Vector3(0.0, sag * 4.0 * t * (1.0 - t), 0.0))
			kit.tube(pts, 0.035, 3, Color(0.22, 0.23, 0.24))
	if not kit.v.is_empty():
		var inst := MeshInstance3D.new()
		inst.mesh = kit.to_mesh(null)
		inst.material_override = Look.solid()
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(inst)

# Three sagging wires from each pole back to the one before it on the same line.
func _add_wires(root: Node3D, idx: PackedInt32Array) -> void:
	var k := MeshKit.new()
	k.kind = MeshKit.M_STEEL
	for i in idx:
		if map.pole_wire[i] == 0 or (sites != null and sites.keeps_out(map.poles[i - 1].x, map.poles[i - 1].z)):
			continue
		var a := Transform3D(Basis(Vector3.UP, map.pole_yaw[i - 1]), map.poles[i - 1])
		var b := Transform3D(Basis(Vector3.UP, map.pole_yaw[i]), map.poles[i])
		var sag := a.origin.distance_to(b.origin) * 0.016
		for w: Vector3 in WIRE_AT:
			var p := a * w
			var q := b * w
			var pts := PackedVector3Array()
			for s in 6:
				var t := s / 5.0
				pts.append(p.lerp(q, t) - Vector3(0.0, sag * 4.0 * t * (1.0 - t), 0.0))
			k.tube(pts, 0.017, 3, Color(0.13, 0.13, 0.14))
	if k.v.is_empty():
		return
	var inst := MeshInstance3D.new()
	inst.mesh = k.to_mesh(null)
	inst.material_override = Look.solid()
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.visibility_range_end = 320.0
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
			"lines": ["ROAD CLOSED", ("END OF PILOT MAP" if map.land_side == 0 else "END OF THIS MAP") if str(c["why"]).begins_with("cut") else "ROAD ENDS"], "w": 2.4, "h": 0.9, "post_h": 1.2}, mats)
		board.position = Vector3(0, 0, 0.3)
		n.add_child(board)

# The dhaba's name on the hall's front wall.
func _add_labels(root: Node3D, k: Vector2i) -> void:
	for bi in map.cell_slot(k, "buildings"):
		var b: Dictionary = map.buildings[bi]
		if b["kind"] == "shop" and int(b["tint"]) % 2 == 0:
			root.add_child(_shop_name(b))
		if b["kind"] != "dhaba_hall":
			continue
		var c: Array = b["centre"]
		var a := float(b["yaw_en"])
		var ev := Vector2(-sin(a), -cos(a))
		var hz := float(b["half"][1])
		var l := Label3D.new()
		l.text = str(map.facility.get("name", ""))
		l.font_size = 64
		l.pixel_size = 0.009
		l.shaded = false
		l.double_sided = false
		l.modulate = Color(0.25, 0.08, 0.05)
		l.position = Vector3(float(c[0]) - ev.x * (hz + 0.02), float(b["base"]) + float(b["height"]) + 0.28, float(c[1]) - ev.y * (hz + 0.02))
		l.rotation.y = atan2(-ev.x, -ev.y)
		root.add_child(l)

# The words on a shop's middle board, Kannada above English. Every other shop has them; they fade out with distance.
func _shop_name(b: Dictionary) -> Label3D:
	var a := float(b["yaw_en"])
	var hx := float(b["half"][0])
	var off := float(b["half"][1]) + 0.215
	var bays := maxi(int(hx * 2.0 / 3.1), 1)
	var bw := hx * 2.0 / bays
	@warning_ignore("integer_division")
	var x := -hx + bw * (bays / 2 + 0.5)
	var words: Array = TownModels.SHOP_NAMES[hash(String(b["id"])) % TownModels.SHOP_NAMES.size()]
	var l := Label3D.new()
	l.text = "\n".join(readable(words))
	l.font_size = 40
	l.pixel_size = minf(0.0062, bw * 0.86 / (24.0 * maxf(String(words[1]).length(), 8.0)))
	l.line_spacing = -8.0
	l.shaded = false
	l.double_sided = false
	l.outline_size = 0
	l.modulate = Color("fff6da")
	l.visibility_range_end = 70.0
	l.position = Vector3(float(b["centre"][0]) + cos(a) * x + sin(a) * off, float(b["base"]) - 0.4 + 3.22, float(b["centre"][1]) - sin(a) * x + cos(a) * off)
	l.rotation.y = a
	return l

# ---------------------------------------------------------------- shared builders
# Windows lends the game Kannada letters; a browser does not, and would show empty boxes. There only the English lines stay.
static func readable(lines: Array) -> Array:
	if not OS.has_feature("web"):
		return lines
	return lines.filter(func(ln: Variant) -> bool:
		for i in str(ln).length():
			if str(ln).unicode_at(i) > 255:
				return false
		return true)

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
	var lines := readable(sg["lines"])
	var kind: String = sg["kind"]
	var face_col := "0c5f3a"
	var text_col := Color(0.97, 0.97, 0.92)
	if kind == "marker":
		face_col = "1c4f9c"
	elif kind == "speed":
		face_col = "f4f4ee"
		text_col = Color(0.05, 0.05, 0.05)
	elif lines.size() >= 3 and str(lines[1]) == "SERVICE ROAD":                    # blue is for services, green for places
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

const PYLON_WIRES := [Vector3(-4.6, 17.4, 0), Vector3(4.6, 17.4, 0), Vector3(-3.9, 21.2, 0), Vector3(3.9, 21.2, 0), Vector3(-3.2, 25.0, 0), Vector3(3.2, 25.0, 0), Vector3(0, 30.0, 0)]
static var pylon_mesh: ArrayMesh

static func _make_pylon() -> ArrayMesh:
	var k := MeshKit.new()
	k.kind = MeshKit.M_STEEL
	var col := Color(0.62, 0.64, 0.65)
	var at := func(y: float) -> float: return lerpf(3.2, 0.75, minf(y / 17.0, 1.0)) if y < 17.0 else lerpf(0.75, 0.12, (y - 17.0) / 13.0)
	var levels := [0.0, 5.0, 9.5, 13.5, 17.0, 21.0, 25.0, 30.0]
	for n in levels.size() - 1:
		var y0: float = levels[n]
		var y1: float = levels[n + 1]
		var r0: float = at.call(y0)
		var r1: float = at.call(y1)
		for q in 4:
			var a := Vector2(1, 1).rotated(q * PI * 0.5)
			var b := Vector2(1, 1).rotated((q + 1) * PI * 0.5)
			k.tube(PackedVector3Array([Vector3(a.x * r0, y0 - (0.4 if n == 0 else 0.0), a.y * r0), Vector3(a.x * r1, y1, a.y * r1)]), 0.10, 3, col)
			k.tube(PackedVector3Array([Vector3(a.x * r0, y0, a.y * r0), Vector3(b.x * r1, y1, b.y * r1)]), 0.05, 3, col)
			k.tube(PackedVector3Array([Vector3(b.x * r0, y0, b.y * r0), Vector3(a.x * r1, y1, a.y * r1)]), 0.05, 3, col)
	for arm: Array in [[18.6, 4.6], [22.4, 3.9], [26.2, 3.2]]:
		for sx: float in [-1.0, 1.0]:
			var tip := Vector3(sx * float(arm[1]), arm[0], 0)
			for z: float in [-0.5, 0.5]:
				k.tube(PackedVector3Array([Vector3(sx * 0.5, float(arm[0]) + 0.1, z), tip]), 0.06, 3, col)
			k.tube(PackedVector3Array([Vector3(sx * 0.35, float(arm[0]) + 1.5, 0), tip]), 0.05, 3, col)
			k.tube(PackedVector3Array([tip, tip - Vector3(0, 1.2, 0)]), 0.09, 5, Color(0.34, 0.22, 0.16))
	return k.to_mesh(null)

const WIRE_AT := [Vector3(-0.95, 7.76, 0.11), Vector3(0.0, 8.41, 0.0), Vector3(0.95, 7.76, 0.11)]       # tops of the insulators below

# The tapering concrete pole of an Indian roadside line: cross-arm, brace and three insulators.
static func _make_pole() -> ArrayMesh:
	var k := MeshKit.new()
	k.kind = MeshKit.M_CONCRETE
	var col := Color(0.70, 0.68, 0.63)
	for f: Array in [[Vector3(1, 0, 0), 0.15, 0.08, 0.10], [Vector3(-1, 0, 0), 0.15, 0.08, 0.10], [Vector3(0, 0, 1), 0.10, 0.07, 0.15], [Vector3(0, 0, -1), 0.10, 0.07, 0.15]]:
		var out: Vector3 = f[0]
		var side := Vector3(out.z, 0, -out.x)
		var top := Vector3(0, 8.2, 0)
		k.quad(out * float(f[1]) - side * float(f[3]), out * float(f[1]) + side * float(f[3]), top + out * float(f[2]) + side * (0.07 if absf(out.x) > 0.5 else 0.08), top + out * float(f[2]) - side * (0.07 if absf(out.x) > 0.5 else 0.08), out, col)
	k.quad(Vector3(-0.08, 8.2, -0.07), Vector3(0.08, 8.2, -0.07), Vector3(0.08, 8.2, 0.07), Vector3(-0.08, 8.2, 0.07), Vector3.UP, col)
	k.kind = MeshKit.M_STEEL
	var steel := Color(0.40, 0.41, 0.42)
	k.box(Vector3(0, 7.5, 0.11), Vector3(2.1, 0.09, 0.08), steel)
	k.tube(PackedVector3Array([Vector3(-0.75, 7.48, 0.11), Vector3(0, 6.8, 0.11)]), 0.02, 3, steel)
	k.tube(PackedVector3Array([Vector3(0.75, 7.48, 0.11), Vector3(0, 6.8, 0.11)]), 0.02, 3, steel)
	k.kind = MeshKit.M_GLASS
	for x: float in [-0.95, 0.0, 0.95]:
		k.lathe(Vector3(x, 7.55 if x != 0.0 else 8.2, 0.11 if x != 0.0 else 0.0), PackedVector2Array([Vector2(0.05, 0.0), Vector2(0.06, 0.12), Vector2(0.03, 0.2), Vector2(0.0, 0.22)]), 6, Color(0.36, 0.20, 0.14), 1)
	return k.to_mesh(null)
