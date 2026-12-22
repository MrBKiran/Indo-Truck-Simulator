extends RefCounted
# Compiled corridor data (written by tools/map/compile_corridor.py) and every question the game asks of it:
# ground height, which road surface is under a point, the legal route between two junctions, and the path a driver
# follows along that route. No nodes and no rendering here, so all of it runs headless and in worker threads.
#
# Game frame: x east, y up, z south. Left of travel along a direction (tx, tz) is (tz, -tx).

const DIR := "res://map/nh48_sira/"                  # the 3.65 km pilot (Phase 2), kept for its tests
var aprons: Array = []               # oriented rectangles {"c", "f", "hl", "hw"} of depot yards (core/road_run.gd fills it)

func on_apron(p: Vector2) -> bool:
	for a: Dictionary in aprons:
		var d: Vector2 = p - a["c"]
		var f: Vector2 = a["f"]
		if absf(d.dot(f)) <= float(a["hl"]) and absf(d.x * -f.y + d.y * f.x) <= float(a["hw"]):
			return true
	return false

const LONG_DIR := "res://map/nh48_sira_30km/"        # NH 48 past Sira (Phase 4), what the road scene opens
const SEG_MUL := 100000
const SEG_PAD := 1.5
const END_CAP_COST_M := 0.3            # see surface(): a hit past a segment's end is worth less than one beside it
const OWN_ROAD_BONUS_M := 0.5          # see surface(): the road the vehicle is already on wins where paved areas overlap
const OWN_KIND_BONUS_M := 0.3          # and so, a little less, does the same kind of road (the next carriageway section)

var ok := false
var error := ""
var manifest := {}
var cell_m := 250.0
var rules := {}
var facility := {}
var credits := ""

# Terrain grid, row 0 is the northernmost (smallest z). Heights in metres.
var t_x0 := 0.0
var t_z0 := 0.0
var t_step := 10.0
var t_nx := 0
var t_nz := 0
var t_h := PackedFloat32Array()
# A long corridor keeps land only in the cells near a road: 25 x 25 heights per cell, one cell after another in t_h.
var land_side := 0                     # 0: t_h is one solid rectangle (the pilot)
var land_cols := 0
var land_rows := 0
var land_slot := PackedInt32Array()    # cell -> place in t_h (in cells), -1 where there is no land
var land_near := PackedInt32Array()    # cell -> itself, or the nearest cell that has land
var land_c0 := Vector2i.ZERO
var tree_range := {}                   # Vector2i cell -> Vector2i(first tree, count), long corridors only

# Road graph.
var edges: Array = []              # Dictionary per edge, see _load_edges
var edge_by_id := {}
var nodes := {}                    # node id -> Vector3
var adj := {}                      # node id -> Array of Vector2i(edge index, +1 forward / -1 reverse)
var seg_cells := {}                # Vector2i cell -> PackedInt32Array of (edge * SEG_MUL + segment)

# Scenery and structures, indexed by cell.
var median_pts := PackedVector3Array()
var median_gap := PackedFloat32Array()
var median_bridge := PackedByteArray()          # 1 where the median lies between the two decks of a bridge
var buildings: Array = []
var poles := PackedVector3Array()
var pole_yaw := PackedFloat32Array()      # direction of the line at each pole
var pole_wire := PackedByteArray()        # 1 when a wire runs back to the pole before it in the list
var places: Array = []                    # mapped towns and villages: {"name", "kind", "at": Vector2}
var pylon_at := PackedVector3Array()      # high-voltage towers at their mapped positions, with the same two columns as the poles
var pylon_yaw := PackedFloat32Array()
var pylon_wire := PackedByteArray()
var islands: Array = []                   # raised medians of divided streets: PackedVector3Array points and PackedFloat32Array half widths
var at_node := {}                         # node id -> PackedInt32Array of every edge that starts or ends there, streets included
var forks := {}                           # node id -> true where three or more roads meet
var street_ends := {}                     # end of a residential street that is on no route node -> Vector3
var street_cells := {}                    # Vector2i cell -> Array of ids in `street_ends`
var fork_cells := {}                      # Vector2i cell -> Array of node ids in `forks`
var trees := PackedFloat32Array()  # five floats per tree: x, y, z, scale, variant
var signs: Array = []
var closures: Array = []
var content := {}                  # Vector2i cell -> {"trees": PackedInt32Array, "poles": ..., "buildings": ..., "signs": ..., "closures": ..., "median": ...}

func _fail(msg: String) -> bool:
	ok = false
	error = msg
	return false

static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / cell_m), floori(z / cell_m))

# ---------------------------------------------------------------- loading
func load_map(dir: String = DIR) -> bool:
	ok = false
	error = ""
	var mf: Variant = _read_json(dir + "manifest.json")
	if typeof(mf) != TYPE_DICTIONARY:
		return _fail("manifest.json is missing or damaged")
	manifest = mf
	var want := String(manifest.get("files", {}).get("map.json", {}).get("sha256", ""))
	if want == "" or FileAccess.get_sha256(dir + "map.json") != want:
		return _fail("map.json does not match the digest in manifest.json")
	var d: Variant = _read_json(dir + "map.json")
	if typeof(d) != TYPE_DICTIONARY or int(d.get("schema", 0)) != 1:
		return _fail("map.json is damaged or from a newer version")
	cell_m = float(d["cell_m"])
	rules = d["rules"]
	var t: Dictionary = d["terrain"]
	t_x0 = float(t["x0"])
	t_z0 = float(t["z0"])
	t_step = float(t["step"])
	t_nx = int(t["nx"])
	t_nz = int(t["nz"])
	trees = PackedFloat32Array()
	land_side = 0
	tree_range = {}
	if d.has("land"):
		if not _load_land(dir, d["land"]):
			return false
	else:
		var hc: Array = t["h_cm"]
		if hc.size() != t_nx * t_nz or t_nx < 2 or t_nz < 2:
			return _fail("terrain grid has the wrong size")
		t_h.resize(hc.size())
		for i in hc.size():
			t_h[i] = float(hc[i]) * 0.01
	nodes.clear()
	for id in d["nodes"]:
		var n: Dictionary = d["nodes"][id]
		nodes[id] = Vector3(float(n["x"]), 0.0, float(n["z"]))
	if not _load_edges(d["edges"], d.get("streets", [])):
		return false
	var m: Dictionary = d["median"]
	median_pts = _vec3s(m["pts"])
	median_gap = PackedFloat32Array()
	for g in m["gap"]:
		median_gap.append(float(g))
	median_bridge = PackedByteArray()
	for g in m["bridge"]:
		median_bridge.append(int(g))
	buildings = d["buildings"]
	poles = PackedVector3Array()
	pole_yaw = PackedFloat32Array()
	pole_wire = PackedByteArray()
	for p in d["poles"]:
		poles.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
		pole_yaw.append(float(p[3]))
		pole_wire.append(int(p[4]))
	pylon_at = PackedVector3Array()
	pylon_yaw = PackedFloat32Array()
	pylon_wire = PackedByteArray()
	for p in d.get("pylons", []):
		pylon_at.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
		pylon_yaw.append(float(p[3]))
		pylon_wire.append(int(p[4]))
	islands = []
	places = []
	for p: Dictionary in d.get("places", []):
		places.append({"name": String(p["name"]), "kind": String(p["kind"]), "at": Vector2(float(p["x"]), float(p["z"]))})
	for run in d.get("islands", []):
		var line := PackedVector3Array()
		var half := PackedFloat32Array()
		for p in run:
			line.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
			half.append(float(p[3]))
		islands.append({"pts": line, "hw": half})
	for tr in d["trees"]:
		for v in tr:
			trees.append(float(v))
	signs = d["signs"]
	closures = d["closures"]
	facility = d["facility"]
	credits = FileAccess.get_file_as_string(dir + "credits.txt")
	_index_content()
	ok = true
	return true

# land.bin: gzip of little-endian float32 values, heights of every listed cell and then the trees, in the same order.
func _load_land(dir: String, l: Dictionary) -> bool:
	var file := String(l["file"])
	var want := String(manifest.get("files", {}).get(file, {}).get("sha256", ""))
	if want == "" or FileAccess.get_sha256(dir + file) != want:
		return _fail("%s does not match the digest in manifest.json" % file)
	var raw := FileAccess.get_file_as_bytes(dir + file).decompress(int(l["raw_bytes"]), FileAccess.COMPRESSION_GZIP)
	var side := int(l["side"])
	var list: Array = l["cells"]
	var counts: Array = l["tree_counts"]
	var n := counts.size()
	var total := 0
	for c in counts:
		total += int(c)
	if n < 1 or list.size() != 2 * n or side != roundi(cell_m / t_step) or raw.size() != 4 * (n * side * side + total * 5):
		return _fail("%s has the wrong size" % file)
	var all := raw.to_float32_array()
	t_h = all.slice(0, n * side * side)
	trees = all.slice(n * side * side)
	land_c0 = cell_of(t_x0 + 1.0, t_z0 + 1.0)
	@warning_ignore("integer_division")
	land_cols = (t_nx - 1) / side
	@warning_ignore("integer_division")
	land_rows = (t_nz - 1) / side
	land_slot.resize(land_cols * land_rows)
	land_slot.fill(-1)
	land_near.resize(land_cols * land_rows)
	land_near.fill(-1)
	var queue := PackedInt32Array()
	var first := 0
	for i in n:
		var cx := int(list[2 * i]) - land_c0.x
		var cz := int(list[2 * i + 1]) - land_c0.y
		if cx < 0 or cz < 0 or cx >= land_cols or cz >= land_rows:
			return _fail("%s lists a cell outside the map" % file)
		var at := cz * land_cols + cx
		land_slot[at] = i
		land_near[at] = at
		queue.append(at)
		tree_range[Vector2i(int(list[2 * i]), int(list[2 * i + 1]))] = Vector2i(first, int(counts[i]))
		first += int(counts[i])
	var head := 0
	while head < queue.size():                                  # spread outwards: every empty cell learns its nearest land
		var at := queue[head]
		head += 1
		var x := at % land_cols
		@warning_ignore("integer_division")
		var z := at / land_cols
		for q: Vector2i in [Vector2i(x - 1, z), Vector2i(x + 1, z), Vector2i(x, z - 1), Vector2i(x, z + 1)]:
			if q.x < 0 or q.y < 0 or q.x >= land_cols or q.y >= land_rows or land_near[q.y * land_cols + q.x] >= 0:
				continue
			land_near[q.y * land_cols + q.x] = land_near[at]
			queue.append(q.y * land_cols + q.x)
	land_side = side
	return true

# False for a cell of a long corridor that has no land: nothing is built there and the truck cannot drive onto it.
func has_land(key: Vector2i) -> bool:
	if land_side == 0:
		return true
	var x := key.x - land_c0.x
	var z := key.y - land_c0.y
	return x >= 0 and z >= 0 and x < land_cols and z < land_rows and land_slot[z * land_cols + x] >= 0

static func _vec3s(flat: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	@warning_ignore("integer_division")
	var n := flat.size() / 3
	out.resize(n)
	for i in n:
		out[i] = Vector3(float(flat[3 * i]), float(flat[3 * i + 1]), float(flat[3 * i + 2]))
	return out

# streets: residential streets. They are drawn and can be driven on, but no route uses them, so they stay out of `adj`.
func _load_edges(list: Array, streets: Array) -> bool:
	edges.clear()
	edge_by_id.clear()
	adj.clear()
	for src in list + streets:
		var e: Dictionary = src.duplicate()
		if not e.has("kind"):
			e.merge({"kind": "street", "cls": "residential", "lanes": 1, "oneway": false, "name": "", "ref": "", "speed_kmh": 20, "mark": "none", "drive_off": 0.0,
				"bridges": [], "authored": false, "fictional": false, "chain": ""})
		var pts := _vec3s(src["pts"])
		if pts.size() < 2:
			return _fail("edge %s has fewer than two points" % src["id"])
		var cum := PackedFloat32Array()
		cum.resize(pts.size())
		var s := 0.0
		for i in pts.size():
			if i > 0:
				s += Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).length()
			cum[i] = s
		e["pts"] = pts
		e["cum"] = cum
		e["len"] = s
		if src.has("narrow"):
			var narrow := {}
			for row: Array in src["narrow"]:
				narrow[int(row[0])] = Vector2(float(row[1]), float(row[2]))
			e["narrow"] = narrow
		e["cost"] = s / maxf(float(e["speed_kmh"]) / 3.6, 1.0)
		if edge_by_id.has(e["id"]):
			return _fail("duplicate edge id %s" % e["id"])
		edge_by_id[e["id"]] = edges.size()
		edges.append(e)
	at_node.clear()
	forks.clear()
	fork_cells.clear()
	street_ends.clear()
	street_cells.clear()
	for ei in edges.size():
		var e: Dictionary = edges[ei]
		for id: String in [e["from"], e["to"]]:
			var there: PackedInt32Array = at_node.get(id, PackedInt32Array())
			there.append(ei)
			at_node[id] = there
		if e["kind"] == "street":
			var line: PackedVector3Array = e["pts"]
			for end: Array in [[e["from"], line[0]], [e["to"], line[line.size() - 1]]]:
				if not street_ends.has(end[0]):
					street_ends[end[0]] = end[1]
					var c := cell_of(end[1].x, end[1].z)
					var ends: Array = street_cells.get(c, [])
					ends.append(end[0])
					street_cells[c] = ends
			continue
		if not nodes.has(e["from"]) or not nodes.has(e["to"]):
			return _fail("edge %s refers to a node that does not exist" % e["id"])
		var a: Array = adj.get(e["from"], [])
		a.append(Vector2i(ei, 1))
		adj[e["from"]] = a
		if not bool(e["oneway"]):
			var b: Array = adj.get(e["to"], [])
			b.append(Vector2i(ei, -1))
			adj[e["to"]] = b
	var height_known := {}                             # a node stands at the height of the first road that uses it
	for e: Dictionary in edges:
		if e["kind"] == "street":
			continue
		var pts: PackedVector3Array = e["pts"]
		for end in [["from", 0], ["to", pts.size() - 1]]:
			var id: String = e[end[0]]
			if not height_known.has(id):
				height_known[id] = true
				nodes[id] = Vector3(nodes[id].x, pts[int(end[1])].y, nodes[id].z)
	for id: String in nodes:
		if at_node.has(id) and at_node[id].size() >= 3:
			forks[id] = true
			var c := cell_of(nodes[id].x, nodes[id].z)
			var there: Array = fork_cells.get(c, [])
			there.append(id)
			fork_cells[c] = there
	seg_cells.clear()
	for ei in edges.size():
		var e: Dictionary = edges[ei]
		var pts: PackedVector3Array = e["pts"]
		var pad := maxf(float(e["wl"]), float(e["wr"])) + SEG_PAD
		for si in pts.size() - 1:
			var a := pts[si]
			var b := pts[si + 1]
			var c0 := cell_of(minf(a.x, b.x) - pad, minf(a.z, b.z) - pad)
			var c1 := cell_of(maxf(a.x, b.x) + pad, maxf(a.z, b.z) + pad)
			for cx in range(c0.x, c1.x + 1):
				for cz in range(c0.y, c1.y + 1):
					var key := Vector2i(cx, cz)
					var arr: PackedInt32Array = seg_cells.get(key, PackedInt32Array())
					arr.append(ei * SEG_MUL + si)
					seg_cells[key] = arr
	return true

func _put(key: Vector2i, slot: String, idx: int) -> void:
	var c: Dictionary = content.get(key, {})
	var arr: PackedInt32Array = c.get(slot, PackedInt32Array())
	arr.append(idx)
	c[slot] = arr
	content[key] = c

func _index_content() -> void:
	content.clear()
	@warning_ignore("integer_division")
	for i in (trees.size() / 5 if land_side == 0 else 0):
		_put(cell_of(trees[5 * i], trees[5 * i + 2]), "trees", i)
	for i in poles.size():
		_put(cell_of(poles[i].x, poles[i].z), "poles", i)
	for i in pylon_at.size():
		_put(cell_of(pylon_at[i].x, pylon_at[i].z), "pylons", i)
	for r in islands.size():
		var line: PackedVector3Array = islands[r]["pts"]
		for i in line.size() - 1:
			_put(cell_of((line[i].x + line[i + 1].x) * 0.5, (line[i].z + line[i + 1].z) * 0.5), "islands", r * SEG_MUL + i)
	for i in buildings.size():
		var c: Array = buildings[i]["centre"]
		_put(cell_of(float(c[0]), float(c[1])), "buildings", i)
	for i in signs.size():
		var p: Array = signs[i]["pos"]
		_put(cell_of(float(p[0]), float(p[2])), "signs", i)
	for i in closures.size():
		var p: Array = closures[i]["pos"]
		_put(cell_of(float(p[0]), float(p[2])), "closures", i)
	for i in median_pts.size() - 1:
		_put(cell_of((median_pts[i].x + median_pts[i + 1].x) * 0.5, (median_pts[i].z + median_pts[i + 1].z) * 0.5), "median", i)

# Indices of one kind of content in a cell ("trees", "poles", "buildings", "signs", "closures", "median").
func cell_slot(key: Vector2i, slot: String) -> PackedInt32Array:
	if land_side > 0 and slot == "trees":
		var span: Vector2i = tree_range.get(key, Vector2i.ZERO)
		return PackedInt32Array(range(span.x, span.x + span.y))
	var c: Dictionary = content.get(key, {})
	return c.get(slot, PackedInt32Array())

# ---------------------------------------------------------------- ground
func terrain_at(i: int, j: int) -> float:
	if land_side > 0:
		i = clampi(i, 0, t_nx - 1)
		j = clampi(j, 0, t_nz - 1)
		@warning_ignore("integer_division")
		var own := mini(j / land_side, land_rows - 1) * land_cols + mini(i / land_side, land_cols - 1)
		var c := land_near[own]
		@warning_ignore("integer_division")
		var lz := clampi(j - (c / land_cols) * land_side, 0, land_side - 1)
		return t_h[(land_slot[c] * land_side + lz) * land_side + clampi(i - (c % land_cols) * land_side, 0, land_side - 1)]
	return t_h[clampi(j, 0, t_nz - 1) * t_nx + clampi(i, 0, t_nx - 1)]

func terrain_h(x: float, z: float) -> float:
	var fx := clampf((x - t_x0) / t_step, 0.0, t_nx - 1.0)
	var fz := clampf((z - t_z0) / t_step, 0.0, t_nz - 1.0)
	var i := mini(int(fx), t_nx - 2)
	var j := mini(int(fz), t_nz - 2)
	var tx := fx - i
	var tz := fz - j
	if land_side > 0:
		var top := terrain_at(i, j) * (1.0 - tx) + terrain_at(i + 1, j) * tx
		return top * (1.0 - tz) + (terrain_at(i, j + 1) * (1.0 - tx) + terrain_at(i + 1, j + 1) * tx) * tz
	var a := t_h[j * t_nx + i]
	var b := t_h[j * t_nx + i + 1]
	var c := t_h[(j + 1) * t_nx + i]
	var dd := t_h[(j + 1) * t_nx + i + 1]
	return (a * (1.0 - tx) + b * tx) * (1.0 - tz) + (c * (1.0 - tx) + dd * tx) * tz

# The height at which something flat may lie on the drawn ground without the soil showing through: the higher of the
# smooth height above and the two triangles the ground mesh is made of.
func paving_h(x: float, z: float) -> float:
	var h := terrain_h(x, z)
	var fx := clampf((x - t_x0) / t_step, 0.0, t_nx - 1.0)
	var fz := clampf((z - t_z0) / t_step, 0.0, t_nz - 1.0)
	var i := mini(int(fx), t_nx - 2)
	var j := mini(int(fz), t_nz - 2)
	var tx := fx - i
	var tz := fz - j
	var a := terrain_at(i, j)
	var d := terrain_at(i + 1, j + 1)
	var k := terrain_at(i + 1, j) if tx > tz else terrain_at(i, j + 1)
	var tri := a + (k - a) * tx + (d - k) * tz if tx > tz else a + (k - a) * tz + (d - k) * tx
	return maxf(h, tri)

# The surface a wheel at (x, z) stands on. ref_y is the height the vehicle was at a moment ago: the candidate nearest
# to it wins, so an overpass deck and the road beneath it stay separate. Without a reference the highest surface wins.
# prefer_edge is the road the vehicle was on a moment ago (or -1): where two paved areas overlap, such as a slip road
# running alongside the carriageway a few tenths of a metre lower, the vehicle stays on its own road and is not pulled
# onto the neighbour's height. Returns {"y", "road" (bool), "edge", "seg", "lat" (metres left of travel), "t"}.
func surface(x: float, z: float, ref_y: float = NAN, prefer_edge: int = -1) -> Dictionary:
	var has_ref := not is_nan(ref_y)
	var prefer_kind: String = String(edges[prefer_edge]["kind"]) if prefer_edge >= 0 and prefer_edge < edges.size() else ""
	var ty := terrain_h(x, z)
	var best := {"y": ty, "road": false, "edge": -1, "seg": -1, "lat": 0.0, "t": 0.0}
	var best_cost := (absf(ty - ref_y) if has_ref else -ty) + 0.6          # roads are preferred to the ground beside them
	var list: PackedInt32Array = seg_cells.get(cell_of(x, z), PackedInt32Array())
	for code in list:
		@warning_ignore("integer_division")
		var ei := code / SEG_MUL
		var si := code % SEG_MUL
		var e: Dictionary = edges[ei]
		var pts: PackedVector3Array = e["pts"]
		var a := pts[si]
		var b := pts[si + 1]
		var dx := b.x - a.x
		var dz := b.z - a.z
		var l2 := dx * dx + dz * dz
		if l2 < 0.000001:
			continue
		var t := clampf(((x - a.x) * dx + (z - a.z) * dz) / l2, 0.0, 1.0)
		var ox := x - (a.x + dx * t)
		var oz := z - (a.z + dz * t)
		var lat := (ox * dz - oz * dx) / sqrt(l2)
		var half: float = float(e["wl"]) if lat > 0.0 else float(e["wr"])
		if ox * ox + oz * oz > half * half:
			continue
		var ry := a.y + (b.y - a.y) * t
		var cost := absf(ry - ref_y) if has_ref else -ry
		# Every segment's strip is a capsule, so a neighbouring segment also "reaches" this point and reports its end
		# vertex's height there. When the reference height equals that vertex height the neighbour would win on height
		# alone and the slope would go flat around each vertex. A hit beyond the segment's end therefore costs a little
		# more than one beside it (a vertex differs from the next by about 0.17 m on a 3.5 % grade over 5 m).
		if t <= 0.0 or t >= 1.0:
			cost += END_CAP_COST_M
		elif ei == prefer_edge:
			cost -= OWN_ROAD_BONUS_M
		elif prefer_kind != "" and e["kind"] == prefer_kind:
			cost -= OWN_KIND_BONUS_M                            # the next section of the same kind of road (nb_01 to nb_02)
		if cost < best_cost:
			best_cost = cost
			best = {"y": ry, "road": true, "edge": ei, "seg": si, "lat": lat, "t": t}
	return best

func height_at(x: float, z: float, ref_y: float = NAN) -> float:
	return float(surface(x, z, ref_y)["y"])

# ---------------------------------------------------------------- routing
func _no_route() -> Dictionary:
	return {"ok": false, "steps": [], "cost": INF, "length": 0.0}

# Turn costs are game values. A truck cannot swing round a hairpin on a two-lane road, so a turn sharper than
# HAIRPIN_FROM_DEG costs time, rising to HAIRPIN_COST_S at HAIRPIN_FULL_DEG. The router only takes one when nothing
# gentler leads to the goal. Ordinary junction turns (up to about a right angle) are free.
const HAIRPIN_FROM_DEG := 100.0
const HAIRPIN_FULL_DEG := 150.0
const HAIRPIN_COST_S := 120.0
const DIR_SPAN_M := 3.0

# Travel direction (x, z) at the start or the end of an edge for a driver going forward or against its stored order,
# measured over about DIR_SPAN_M so that a stub of a few centimetres cannot turn it.
func edge_dir(edge_idx: int, fwd: bool, at_end: bool) -> Vector2:
	var pts: PackedVector3Array = edges[edge_idx]["pts"]
	var n := pts.size()
	var stored_end := at_end == fwd                   # the end of travel is the stored end only when going forward
	var i := n - 1 if stored_end else 0
	var step := -1 if stored_end else 1
	var j := i + step
	var here := Vector2(pts[i].x, pts[i].z)
	while j + step >= 0 and j + step < n and Vector2(pts[j].x, pts[j].z).distance_to(here) < DIR_SPAN_M:
		j += step
	var d := Vector2(pts[i].x - pts[j].x, pts[i].z - pts[j].z)        # from the inner vertex out to the end vertex
	if d.length() < 0.0001:
		return Vector2(0, -1)
	d = d.normalized()
	return d if at_end else -d                         # arriving runs outwards, leaving runs inwards

# Angle in degrees between arriving at the end of one step and leaving along the next (0 = straight on, 180 = U-turn).
func turn_degrees(e_in: int, fwd_in: bool, e_out: int, fwd_out: bool) -> float:
	var a := edge_dir(e_in, fwd_in, true)
	var b := edge_dir(e_out, fwd_out, false)
	return rad_to_deg(acos(clampf(a.dot(b), -1.0, 1.0)))

func _turn_cost(e_in: int, fwd_in: bool, e_out: int, fwd_out: bool) -> float:
	var deg := turn_degrees(e_in, fwd_in, e_out, fwd_out)
	return HAIRPIN_COST_S * clampf((deg - HAIRPIN_FROM_DEG) / (HAIRPIN_FULL_DEG - HAIRPIN_FROM_DEG), 0.0, 1.0)

# Cheapest legal route between two graph nodes. steps: [{"e": edge index, "fwd": bool}]. One-way edges are only
# taken forward; nothing connects the two carriageways except edges that really exist in the graph. Hairpin turns are
# charged (see above). If the driver is already on a road, pass the edge they arrive on so that the first turn counts.
func route(from_node: String, to_node: String, in_edge := -1, in_fwd := true) -> Dictionary:
	if not nodes.has(from_node) or not nodes.has(to_node):
		return _no_route()
	if from_node == to_node:
		return {"ok": true, "steps": [], "cost": 0.0, "length": 0.0}
	# State: an edge driven in one direction (edge * 2, plus 1 when against its stored order); its cost is the
	# cost of having reached the far end of that edge.
	var dist := {}
	var prev := {}
	var done := {}
	var heap := PackedVector2Array()                      # binary heap of (cost, state), cheapest first
	for st: Vector2i in adj.get(from_node, []):
		var s := st.x * 2 + (0 if st.y > 0 else 1)
		var c := float(edges[st.x]["cost"])
		if in_edge >= 0:
			c += _turn_cost(in_edge, in_fwd, st.x, st.y > 0)
		if c < float(dist.get(s, INF)):
			dist[s] = c
			prev[s] = -1
			_heap_push(heap, c, s)
	var goal := -1
	while not heap.is_empty():
		var top := _heap_pop(heap)
		var u := int(top.y)
		if done.has(u):
			continue                                      # an older, dearer entry of a state already settled
		var best := float(dist[u])
		done[u] = true
		var e: int = u >> 1
		var fwd := (u & 1) == 0
		var end_node: String = edges[e]["to"] if fwd else edges[e]["from"]
		if end_node == to_node:
			goal = u
			break
		for st: Vector2i in adj.get(end_node, []):
			var s2 := st.x * 2 + (0 if st.y > 0 else 1)
			if done.has(s2):
				continue
			var c2: float = best + float(edges[st.x]["cost"]) + _turn_cost(e, fwd, st.x, st.y > 0)
			if c2 < float(dist.get(s2, INF)):
				dist[s2] = c2
				prev[s2] = u
				_heap_push(heap, c2, s2)
	if goal < 0:
		return _no_route()
	var steps: Array = []
	var length := 0.0
	var at := goal
	while at >= 0:
		var ae: int = at >> 1
		steps.push_front({"e": ae, "fwd": (at & 1) == 0})
		length += float(edges[ae]["len"])
		at = int(prev[at])
	return {"ok": true, "steps": steps, "cost": dist[goal], "length": length}

static func _heap_push(h: PackedVector2Array, cost: float, state: int) -> void:
	h.append(Vector2(cost, state))
	var i := h.size() - 1
	while i > 0:
		var up := (i - 1) >> 1
		if h[up].x <= h[i].x:
			break
		var t := h[up]
		h[up] = h[i]
		h[i] = t
		i = up

static func _heap_pop(h: PackedVector2Array) -> Vector2:
	var out := h[0]
	var last := h[h.size() - 1]
	h.resize(h.size() - 1)
	if h.is_empty():
		return out
	h[0] = last
	var i := 0
	while true:
		var k := 2 * i + 1
		if k >= h.size():
			break
		if k + 1 < h.size() and h[k + 1].x < h[k].x:
			k += 1
		if h[i].x <= h[k].x:
			break
		var t := h[i]
		h[i] = h[k]
		h[k] = t
		i = k
	return out

# Route that passes through every waypoint in order (so a test or a demo can insist on the dhaba, say).
func route_via(waypoints: Array) -> Dictionary:
	var steps: Array = []
	var cost := 0.0
	var length := 0.0
	var in_edge := -1
	var in_fwd := true
	for i in waypoints.size() - 1:
		var r := route(waypoints[i], waypoints[i + 1], in_edge, in_fwd)
		if not r["ok"]:
			return _no_route()
		steps.append_array(r["steps"])
		cost += float(r["cost"])
		length += float(r["length"])
		if not r["steps"].is_empty():
			var last: Dictionary = r["steps"][r["steps"].size() - 1]
			in_edge = int(last["e"])
			in_fwd = bool(last["fwd"])
	return {"ok": true, "steps": steps, "cost": cost, "length": length}

# A driver is on edge `edge_idx` heading the given way and has just missed (or ignored) the planned turn:
# finish this edge, then take the cheapest legal way to the goal.
func route_after(edge_idx: int, fwd: bool, to_node: String) -> Dictionary:
	var e: Dictionary = edges[edge_idx]
	var end_node: String = e["to"] if fwd else e["from"]
	var rest := route(end_node, to_node, edge_idx, fwd)
	if not rest["ok"]:
		return rest
	var steps: Array = [{"e": edge_idx, "fwd": fwd}]
	steps.append_array(rest["steps"])
	return {"ok": true, "steps": steps, "cost": float(e["cost"]) + float(rest["cost"]), "length": float(e["len"]) + float(rest["length"])}

# Unit travel direction (x, z) at vertex i of an edge, for a driver going forward or against the stored order.
# Neighbours closer than 2 m are skipped: where an edge was split at a junction a stub of a few centimetres can
# remain, and the direction measured across it is noise that would twist the road strip and the lane line.
func tangent_at(edge_idx: int, i: int, fwd: bool) -> Vector2:
	var pts: PackedVector3Array = edges[edge_idx]["pts"]
	var p := Vector2(pts[i].x, pts[i].z)
	var lo := maxi(i - 1, 0)
	while lo > 0 and Vector2(pts[lo].x, pts[lo].z).distance_to(p) < 2.0:
		lo -= 1
	var hi := mini(i + 1, pts.size() - 1)
	while hi < pts.size() - 1 and Vector2(pts[hi].x, pts[hi].z).distance_to(p) < 2.0:
		hi += 1
	var t := Vector2(pts[hi].x - pts[lo].x, pts[hi].z - pts[lo].z)
	if t.length() < 0.0001:
		return Vector2(0, -1)
	t = t.normalized()
	return t if fwd else -t

# The line a driver follows along a route: each edge's centreline moved to the lane a driver uses on it
# (outer lane on the carriageway, left of centre on two-way roads, as left-hand traffic keeps).
func drive_path(steps: Array) -> PackedVector3Array:
	return drive_plan(steps)["pts"]

# Same line, with the data a driver needs along it, one entry per point: "kmh" (game speed for that road),
# "edge" (edge index) and "fwd" (true when travelling in the stored order of the edge).
func drive_plan(steps: Array) -> Dictionary:
	var out := PackedVector3Array()
	var kmh := PackedFloat32Array()
	var edge := PackedInt32Array()
	var fwd := PackedByteArray()
	for s in steps:
		var e: Dictionary = edges[s["e"]]
		var pts: PackedVector3Array = e["pts"]
		var n := pts.size()
		var off := float(e["drive_off"])
		for k in n:
			var i: int = k if s["fwd"] else n - 1 - k
			var t := tangent_at(s["e"], i, s["fwd"])
			var p := pts[i]
			var q := Vector3(p.x + t.y * off, p.y, p.z - t.x * off)
			if k == 0 and out.size() > 0 and Vector2(out[out.size() - 1].x - q.x, out[out.size() - 1].z - q.z).length() < 6.0:
				continue
			out.append(q)
			kmh.append(float(e["speed_kmh"]))
			edge.append(s["e"])
			fwd.append(1 if s["fwd"] else 0)
	return {"pts": out, "kmh": kmh, "edge": edge, "fwd": fwd}

# Point `s` metres along a plan (from drive_plan) and the unit travel direction (x, z) there.
static func plan_point(plan: Dictionary, s: float) -> Dictionary:
	var pts: PackedVector3Array = plan["pts"]
	var acc := 0.0
	for i in pts.size() - 1:
		var d := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z)
		var l := d.length()
		if acc + l >= s and l > 0.0001:
			return {"p": pts[i].lerp(pts[i + 1], clampf((s - acc) / l, 0.0, 1.0)), "t": d / l, "i": i}
		acc += l
	var n := pts.size()
	var last := Vector2(pts[n - 1].x - pts[n - 2].x, pts[n - 1].z - pts[n - 2].z).normalized()
	return {"p": pts[n - 1], "t": last, "i": n - 2}

func path_length(path: PackedVector3Array) -> float:
	var s := 0.0
	for i in range(1, path.size()):
		s += Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
	return s

# True if segment `seg` of edge `edge_idx` lies on a bridge (its deck is above the ground).
func on_bridge(edge_idx: int, seg: int) -> bool:
	var cum: PackedFloat32Array = edges[edge_idx]["cum"]
	for r in edges[edge_idx]["bridges"]:
		if cum[seg + 1] >= float(r[0]) and cum[seg] <= float(r[1]):
			return true
	return false

func node_pos(id: String) -> Vector3:
	return nodes.get(id, Vector3.ZERO)

# Checks the data contract the rest of the game relies on. Returns a list of problems (empty when sound).
func validate() -> Array[String]:
	var bad: Array[String] = []
	if not ok:
		bad.append("map not loaded: " + error)
		return bad
	for e in edges:
		var pts: PackedVector3Array = e["pts"]
		for p in pts:
			if not is_finite(p.x) or not is_finite(p.y) or not is_finite(p.z):
				bad.append("edge %s has a non-finite point" % e["id"])
				break
		if float(e["len"]) < 5.0:
			bad.append("edge %s is shorter than 5 m" % e["id"])
		for i in range(1, pts.size()):
			if absf(pts[i].y - pts[i - 1].y) > 0.7:
				bad.append("edge %s has a height step above 0.7 m at vertex %d" % [e["id"], i])
				break
	var arrives := {}
	for e in edges:
		arrives[e["to"]] = true
	for id in nodes:
		if not adj.has(id) and not arrives.has(id):
			bad.append("node %s is not used by any edge" % id)
	return bad
