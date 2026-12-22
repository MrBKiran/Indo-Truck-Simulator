extends RefCounted
# Builds the geometry of one 250 m map cell as plain arrays (no nodes, no GPU resources), so it can run in a worker
# thread. The streamer turns the result into meshes on the main thread. Everything is original low-polygon geometry.
#
# build_cell() returns {"key": Vector2i, "soups": {name: Soup}, "obbs": [ {id, cx, cz, hx, hz, yaw, y0, y1} ]}.
# Soup names: "terrain" and "solid" (vertex colours) "road|<signature>" (textured strips, see road_mat.gd)
# and "bank" (the earth slopes beside them, drawn as bare soil like the terrain).
#
# Winding: Godot draws a triangle (a, b, c) front-facing when it looks clockwise; its front normal is (c-a) x (b-a).

const RoadMap = preload("res://core/road_map.gd")
const RoadMat = preload("res://core/road_mat.gd")
const Plants = preload("res://core/plants.gd")
const MeshKit = preload("res://core/mesh_kit.gd")
const TownModels = preload("res://core/town_models.gd")

const PERIOD := 9.0
const BARRIER_H := 0.9
const BARRIER_HALF := 0.27
const PARAPET_H := 0.95
const DECK_T := 1.3
const Junctions = preload("res://core/junctions.gd")
const LIFT := Junctions.LIFT
const CONCRETE := Color(0.62, 0.62, 0.60)
const PAINT := Color(0.9, 0.89, 0.82)

class Soup:
	extends RefCounted
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var uv2 := PackedVector2Array()        # only filled for junctions
	var i := PackedInt32Array()
	var kind := 0                          # MeshKit.M_* surface of the quads added next (vertex alpha)

	# Adds a MeshKit model at a place in the world.
	func add_kit(k: MeshKit, at: Transform3D) -> void:
		var base := v.size()
		v.append_array(at * k.v)
		n.append_array(Transform3D(at.basis, Vector3.ZERO) * k.n)
		c.append_array(k.c)
		uv.append_array(k._uvs())
		for j in k.i:
			i.append(base + j)

	func vert(p: Vector3, nrm: Vector3, u: Vector2, col: Color) -> int:
		v.append(p)
		n.append(nrm)
		uv.append(u)
		c.append(col)
		return v.size() - 1

	func tri(a: int, b: int, d: int) -> void:
		i.append(a)
		i.append(b)
		i.append(d)

	# Quad whose corners a, b, c, d run around its edge; wound so the front faces `out`.
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, col: Color) -> void:
		var front := (c - a).cross(b - a)
		col.a = float(kind) / 15.0
		var along := Vector3.UP.cross(out)
		along = along.normalized() if along.length() > 0.3 else Vector3.ZERO
		var m := func(p: Vector3) -> Vector2: return Vector2(p.dot(along), -p.y) if along != Vector3.ZERO else Vector2(p.x, p.z)
		var ia: int
		var ib: int
		var ic: int
		var id: int
		if front.dot(out) >= 0.0:
			ia = vert(a, out, m.call(a), col)
			ib = vert(b, out, m.call(b), col)
			ic = vert(c, out, m.call(c), col)
			id = vert(d, out, m.call(d), col)
		else:
			ia = vert(a, out, m.call(a), col)
			ib = vert(d, out, m.call(d), col)
			ic = vert(c, out, m.call(c), col)
			id = vert(b, out, m.call(b), col)
		tri(ia, ib, ic)
		tri(ia, ic, id)

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_COLOR] = c
		if uv2.size() == v.size():
			a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_INDEX] = i
		return a

static func _soup(soups: Dictionary, name: String) -> Soup:
	if not soups.has(name):
		soups[name] = Soup.new()
	return soups[name]

static func yaw_of(t: Vector2) -> float:
	return atan2(-t.x, -t.y)               # vehicle convention: forward is (-sin yaw, -cos yaw)

# region: how the land looks and what grows there (core/look.gd); empty builds the bare geometry. sites: core/road_sites.gd or null.
static func build_cell(map: RoadMap, cx: int, cz: int, region := {}, sites = null) -> Dictionary:
	var key := Vector2i(cx, cz)
	var soups := {}
	var obbs: Array = []
	var dist := Plants.road_distance(map, key)
	_terrain(map, cx, cz, _soup(soups, "terrain"), dist)
	_roads(map, key, soups, obbs)
	dist = Junctions.build(map, key, _soup(soups, "junction"), dist, Plants.RASTER)
	Junctions.marks(map, key, _soup(soups, "junction"))
	var solid := _soup(soups, "solid")
	solid.kind = MeshKit.M_PLASTER
	_islands(map, key, solid, obbs)
	_median(map, key, soups, obbs)
	_buildings(map, key, soups, obbs)
	_facility(map, key, soups)
	_closures(map, key, obbs)
	var life := TownModels.street_life(map, key, dist, Plants.RASTER, sites) if not region.is_empty() else {}
	return {"key": key, "soups": soups, "obbs": obbs, "life": life, "plants": Plants.scatter(map, key, region, dist, sites) if not region.is_empty() else {}}

# ---------------------------------------------------------------- terrain
# The colours come from shaders/ground.gdshader; the mesh only says how near a road each point is.
static func _terrain(map: RoadMap, cx: int, cz: int, s: Soup, dist: PackedFloat32Array) -> void:
	var n := roundi(map.cell_m / map.t_step)
	var i0 := roundi((cx * map.cell_m - map.t_x0) / map.t_step)
	var j0 := roundi((cz * map.cell_m - map.t_z0) / map.t_step)
	var x0 := cx * map.cell_m
	var z0 := cz * map.cell_m
	var base := s.v.size()
	var row := int(map.cell_m / Plants.RASTER) + 1
	for j in n + 1:
		for i in n + 1:
			var gi := i0 + i
			var gj := j0 + j
			var hx := map.terrain_at(gi + 1, gj) - map.terrain_at(gi - 1, gj)
			var hz := map.terrain_at(gi, gj + 1) - map.terrain_at(gi, gj - 1)
			var nrm := Vector3(-hx, 2.0 * map.t_step, -hz).normalized()
			var x := x0 + i * map.t_step
			var near_road := dist[int(j * map.t_step / Plants.RASTER) * row + int(i * map.t_step / Plants.RASTER)]
			var verge := 1.0 - smoothstep(1.0, 13.0, near_road)            # bare soil beside the road, cover and fields further out
			var z := z0 + j * map.t_step
			s.vert(Vector3(x, map.terrain_at(gi, gj), z), nrm, Vector2.ZERO, Color(verge, clampf(1.0 - (1.0 - nrm.y) * 2.0, 0.55, 1.0), 0.0))
	for j in n:
		for i in n:
			var a := base + j * (n + 1) + i
			var d := a + n + 1
			s.tri(a, a + 1, d + 1)
			s.tri(a, d + 1, d)

# ---------------------------------------------------------------- roads
static func _roads(map: RoadMap, key: Vector2i, soups: Dictionary, obbs: Array) -> void:
	var list: PackedInt32Array = map.seg_cells.get(key, PackedInt32Array())
	for code in list:
		@warning_ignore("integer_division")
		var ei := code / RoadMap.SEG_MUL
		var si := code % RoadMap.SEG_MUL
		var e: Dictionary = map.edges[ei]
		var pts: PackedVector3Array = e["pts"]
		var mid := (pts[si] + pts[si + 1]) * 0.5
		if map.cell_of(mid.x, mid.z) != key:
			continue                                   # built by the cell that owns this segment's midpoint
		_strip(map, ei, si, soups, obbs)

static func _left(t: Vector2) -> Vector2:
	return Vector2(t.y, -t.x)

static func _strip(map: RoadMap, ei: int, si: int, soups: Dictionary, obbs: Array) -> void:
	var e: Dictionary = map.edges[ei]
	var pts: PackedVector3Array = e["pts"]
	var cum: PackedFloat32Array = e["cum"]
	var wl := float(e["wl"])
	var wr := float(e["wr"])
	var lift: float = LIFT[e["kind"]]
	var a := pts[si]
	var b := pts[si + 1]
	var l0 := _left(map.tangent_at(ei, si, true))
	var l1 := _left(map.tangent_at(ei, si + 1, true))
	var w0: Vector2 = e["narrow"].get(si, Vector2(wl, wr)) if e.has("narrow") else Vector2(wl, wr)      # soil edges stop short of another road
	var w1: Vector2 = e["narrow"].get(si + 1, Vector2(wl, wr)) if e.has("narrow") else Vector2(wl, wr)
	var pl0 := Vector3(a.x + l0.x * w0.x, a.y + lift, a.z + l0.y * w0.x)
	var pr0 := Vector3(a.x - l0.x * w0.y, a.y + lift, a.z - l0.y * w0.y)
	var pl1 := Vector3(b.x + l1.x * w1.x, b.y + lift, b.z + l1.y * w1.x)
	var pr1 := Vector3(b.x - l1.x * w1.y, b.y + lift, b.z - l1.y * w1.y)
	var full := wl + wr
	var s := _soup(soups, "road|" + RoadMat.signature(e))
	var v0 := cum[si] / PERIOD
	var v1 := cum[si + 1] / PERIOD
	var c0 := Color(_worn(map, e, cum[si]), 1, 1)
	var c1 := Color(_worn(map, e, cum[si + 1]), 1, 1)
	var i0 := s.vert(pl0, Vector3.UP, Vector2((wr + w0.x) / full, v0), c0)
	var i1 := s.vert(pl1, Vector3.UP, Vector2((wr + w1.x) / full, v1), c1)
	var i2 := s.vert(pr1, Vector3.UP, Vector2((wr - w1.y) / full, v1), c1)
	var i3 := s.vert(pr0, Vector3.UP, Vector2((wr - w0.y) / full, v0), c0)
	s.tri(i0, i1, i2)
	s.tri(i0, i2, i3)
	if not map.on_bridge(ei, si):
		for side: float in [1.0, -1.0]:
			_drop(map, ei, si, side, pl0 if side > 0.0 else pr0, pl1 if side > 0.0 else pr1, l0 * side, l1 * side, soups, obbs)
		return
	# Deck: concrete faces below the surface and a parapet along each edge.
	var sc := _soup(soups, "solid")
	sc.kind = MeshKit.M_CONCRETE
	var down := Vector3(0, -DECK_T, 0)
	var lw0 := Vector3(l0.x, 0, l0.y)
	sc.quad(pl0, pl1, pl1 + down, pl0 + down, lw0, CONCRETE)
	sc.quad(pr0, pr1, pr1 + down, pr0 + down, -lw0, CONCRETE)
	sc.quad(pl0 + down, pl1 + down, pr1 + down, pr0 + down, Vector3.DOWN, CONCRETE.darkened(0.2))
	var up := Vector3(0, PARAPET_H, 0)
	var inset := 0.4
	for side: float in [1.0, -1.0]:
		var w: float = wl if side > 0.0 else wr
		var o0 := Vector3(a.x + l0.x * side * w, a.y + lift, a.z + l0.y * side * w)
		var o1 := Vector3(b.x + l1.x * side * w, b.y + lift, b.z + l1.y * side * w)
		var q0 := Vector3(a.x + l0.x * side * (w - inset), a.y + lift, a.z + l0.y * side * (w - inset))
		var q1 := Vector3(b.x + l1.x * side * (w - inset), b.y + lift, b.z + l1.y * side * (w - inset))
		var out := Vector3(l0.x * side, 0, l0.y * side)
		sc.quad(o0, o1, o1 + up, o0 + up, out, CONCRETE)
		sc.quad(q0, q1, q1 + up, q0 + up, -out, CONCRETE)
		sc.quad(o0 + up, o1 + up, q1 + up, q0 + up, Vector3.UP, CONCRETE.lightened(0.1))
		var along := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		if si == 0 or not map.on_bridge(ei, si - 1):                # the wall ends in a solid post, not in mid-air
			_wall_end(sc, o0, q0, -along)
		if si == pts.size() - 2 or not map.on_bridge(ei, si + 1):
			_wall_end(sc, o1, q1, along)
		var t := Vector2(b.x - a.x, b.z - a.z)
		var length := t.length()
		if length > 0.01:
			t /= length
			var mid := (a + b) * 0.5
			var l := _left(t)
			var c := Vector2(mid.x, mid.z) + l * side * (w - inset * 0.5)
			obbs.append({"id": "par|%d|%d|%d" % [ei, si, int(side)], "cx": c.x, "cz": c.y, "hx": length * 0.5 + 0.05, "hz": inset * 0.5,
				"yaw": yaw_of(t), "y0": minf(a.y, b.y) - 0.3, "y1": maxf(a.y, b.y) + PARAPET_H})

const WALL_M := 1.2                    # a road standing this far above the land beside it gets a wall and a barrier

# What holds a road up where the land beside its edge is lower: an earth slope, or a retaining wall with a barrier on top.
static func _drop(map: RoadMap, ei: int, si: int, side: float, p0: Vector3, p1: Vector3, n0: Vector2, n1: Vector2, soups: Dictionary, obbs: Array) -> void:
	var out0 := Vector3(n0.x, 0, n0.y)
	var out1 := Vector3(n1.x, 0, n1.y)
	var g0 := map.terrain_h(p0.x + n0.x, p0.z + n0.y)
	var g1 := map.terrain_h(p1.x + n1.x, p1.z + n1.y)
	var h := maxf(p0.y - g0, p1.y - g1)
	if h < 0.55:
		return
	if not _walled(map, ei, si, side) or not (_walled(map, ei, si - 1, side) or _walled(map, ei, si + 1, side)):       # no single pieces
		var s := _soup(soups, "bank")
		var a := [p0, p1, p1 + out1 * clampf(p1.y - g1, 0.05, 2.0) + Vector3(0, minf(g1 - p1.y, 0.0) - 0.3, 0), p0 + out0 * clampf(p0.y - g0, 0.05, 2.0) + Vector3(0, minf(g0 - p0.y, 0.0) - 0.3, 0)]
		var q := PackedInt32Array()
		for i in 4:
			q.append(s.vert(a[i], Vector3.UP, Vector2.ZERO, Color(1.0, 0.86, 0.0)))
		if side > 0.0:
			q.reverse()
		s.tri(q[0], q[1], q[2])
		s.tri(q[0], q[2], q[3])
		return
	var sc := _soup(soups, "solid")
	sc.kind = MeshKit.M_CONCRETE
	var foot0 := Vector3(p0.x, minf(g0, p0.y) - 1.2, p0.z)
	var foot1 := Vector3(p1.x, minf(g1, p1.y) - 1.2, p1.z)
	sc.quad(foot0, foot1, p1, p0, out0, CONCRETE.darkened(0.08))
	var up := Vector3(0, PARAPET_H, 0)
	var q0 := p0 - out0 * 0.3
	var q1 := p1 - out1 * 0.3
	sc.quad(p0, p1, p1 + up, p0 + up, out0, CONCRETE)
	sc.quad(q0, q1, q1 + up, q0 + up, -out0, CONCRETE)
	sc.quad(p0 + up, p1 + up, q1 + up, q0 + up, Vector3.UP, CONCRETE.lightened(0.1))
	var t := _vec2(p0, p1)
	for e: Array in [[p0, q0, -t], [p1, q1, t]]:                   # closed ends, hidden where the wall goes on
		sc.quad(e[0], e[1], e[1] + up, e[0] + up, Vector3(e[2].x, 0, e[2].y), Color(0.85, 0.66, 0.12))
	var mid := (p0 + p1 + q0 + q1) * 0.25
	obbs.append({"id": "wall|%d|%d|%d" % [ei, si, int(side)], "cx": mid.x, "cz": mid.z, "hx": Vector2(p1.x - p0.x, p1.z - p0.z).length() * 0.5 + 0.03, "hz": 0.15,
		"yaw": yaw_of(t), "y0": minf(p0.y, p1.y) - 0.3, "y1": maxf(p0.y, p1.y) + PARAPET_H})

# True when this piece of the road's edge is high enough above free land for a retaining wall.
static func _walled(map: RoadMap, ei: int, si: int, side: float) -> bool:
	var e: Dictionary = map.edges[ei]
	var pts: PackedVector3Array = e["pts"]
	if si < 0 or si > pts.size() - 2 or map.on_bridge(ei, si) or _height_over(map, ei, si, side) < WALL_M:
		return false
	var n := _left(map.tangent_at(ei, si, true)) * side * ((float(e["wl"]) if side > 0.0 else float(e["wr"])) + 1.0)
	if _beside(map, ei, si, (pts[si] + pts[si + 1]) * 0.5 + Vector3(n.x, 0, n.y)):
		return false
	for i: int in [si, si + 1]:                                 # nor in the lanes of any road, whatever its height
		var narrow: Vector2 = e["narrow"].get(i, Vector2(float(e["wl"]), float(e["wr"]))) if e.has("narrow") else Vector2(float(e["wl"]), float(e["wr"]))
		var out := _left(map.tangent_at(ei, i, true)) * side * (narrow.x if side > 0.0 else narrow.y)
		var p := Vector2(pts[i].x + out.x, pts[i].z + out.y)
		for code in Junctions.near_codes(map, p.x, p.y):
			@warning_ignore("integer_division")
			var o: Dictionary = map.edges[code / RoadMap.SEG_MUL]
			var a: Vector3 = o["pts"][code % RoadMap.SEG_MUL]
			var b: Vector3 = o["pts"][code % RoadMap.SEG_MUL + 1]
			if absf(a.y - pts[i].y) < 5.0 and Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(p) < minf(float(o["pl"]), float(o["pr"])) - 0.1:
				return false
	return true

# How far the road stands above the land beside it, averaged over some 45 m, so that walls neither break off nor stand alone.
static func _height_over(map: RoadMap, ei: int, si: int, side: float) -> float:
	var e: Dictionary = map.edges[ei]
	var pts: PackedVector3Array = e["pts"]
	var w := (float(e["wl"]) if side > 0.0 else float(e["wr"])) + 1.0
	var sum := 0.0
	for k: int in [-4, -2, 0, 2, 4]:
		var i := clampi(si + k, 0, pts.size() - 1)
		var n := _left(map.tangent_at(ei, i, true)) * side * w
		sum += pts[i].y - map.terrain_h(pts[i].x + n.x, pts[i].z + n.y)
	return sum / 5.0

# True when another road at about the same height runs within a few metres of p: a slip road leaves here, so no wall.
static func _beside(map: RoadMap, ei: int, si: int, p: Vector3) -> bool:
	for code in Junctions.near_codes(map, p.x, p.z):
		@warning_ignore("integer_division")
		var oi := code / RoadMap.SEG_MUL
		if oi == ei:
			continue
		var e: Dictionary = map.edges[oi]
		var a: Vector3 = e["pts"][code % RoadMap.SEG_MUL]
		var b: Vector3 = e["pts"][code % RoadMap.SEG_MUL + 1]
		var c := Geometry3D.get_closest_point_to_segment(p, a, b)
		if absf(c.y - p.y) < 1.2 and Vector2(c.x - p.x, c.z - p.z).length() < maxf(float(e["pl"]), float(e["pr"])) + 2.5:
			return true
	return false

static func _wall_end(s: Soup, o: Vector3, q: Vector3, out: Vector3) -> void:
	var foot := Vector3(0, -1.4, 0)
	var head := Vector3(0, PARAPET_H + 0.12, 0)
	var back := out * 0.45
	for f: Array in [[o + back, q + back, out], [o, o + back, (o - q).normalized()], [q, q + back, (q - o).normalized()]]:
		s.quad(f[0] + foot, f[1] + foot, f[1] + head, f[0] + head, f[2], Color(0.85, 0.66, 0.12))
	s.quad(o + head, o + back + head, q + back + head, q + head, Vector3.UP, CONCRETE.lightened(0.1))
	s.quad(o + Vector3(0, PARAPET_H, 0), q + Vector3(0, PARAPET_H, 0), q + head, o + head, -out, Color(0.85, 0.66, 0.12))

# How clear the polished wheel tracks are (0..1): they fade out towards a junction, where wheels go every way.
static func _worn(map: RoadMap, e: Dictionary, at: float) -> float:
	var d := 40.0
	if map.forks.has(e["from"]):
		d = minf(d, at)
	if map.forks.has(e["to"]):
		d = minf(d, float(e["len"]) - at)
	return clampf((d - 10.0) / 25.0, 0.0, 1.0)

# ---------------------------------------------------------------- medians of divided streets
const KERB_H := 0.26

static func _islands(map: RoadMap, key: Vector2i, s: Soup, obbs: Array) -> void:
	s.kind = MeshKit.M_CONCRETE
	for code in map.cell_slot(key, "islands"):
		@warning_ignore("integer_division")
		var run: Dictionary = map.islands[code / RoadMap.SEG_MUL]
		var i := code % RoadMap.SEG_MUL
		var pts: PackedVector3Array = run["pts"]
		var hw: PackedFloat32Array = run["hw"]
		var a := pts[i]
		var b := pts[i + 1]
		var la := _left(_vec2(pts[maxi(i - 1, 0)], pts[i + 1]))
		var lb := _left(_vec2(pts[i], pts[mini(i + 2, pts.size() - 1)]))
		var foot := Vector3(0, -0.25, 0)
		var up := Vector3(0, KERB_H, 0)
		var col := Color(0.86, 0.68, 0.10) if i % 2 == 0 else Color(0.09, 0.09, 0.09)
		var c := [a + Vector3(la.x, 0, la.y) * hw[i], b + Vector3(lb.x, 0, lb.y) * hw[i + 1], b - Vector3(lb.x, 0, lb.y) * hw[i + 1], a - Vector3(la.x, 0, la.y) * hw[i]]
		s.quad(c[0] + foot, c[1] + foot, c[1] + up, c[0] + up, Vector3(la.x, 0, la.y), col)
		s.quad(c[3] + foot, c[2] + foot, c[2] + up, c[3] + up, Vector3(-la.x, 0, -la.y), col)
		s.quad(c[0] + up, c[1] + up, c[2] + up, c[3] + up, Vector3.UP, Color(0.56, 0.53, 0.49))
		var t := _vec2(a, b)
		if i == 0:
			s.quad(c[0] + foot, c[3] + foot, c[3] + up, c[0] + up, Vector3(-t.x, 0, -t.y), col)
		if i == pts.size() - 2:
			s.quad(c[1] + foot, c[2] + foot, c[2] + up, c[1] + up, Vector3(t.x, 0, t.y), col)
		obbs.append({"id": "isl|%d" % code, "cx": (a.x + b.x) * 0.5, "cz": (a.z + b.z) * 0.5, "hx": Vector2(b.x - a.x, b.z - a.z).length() * 0.5 + 0.03,
			"hz": (hw[i] + hw[i + 1]) * 0.5, "yaw": yaw_of(t), "y0": minf(a.y, b.y) - 0.3, "y1": maxf(a.y, b.y) + KERB_H})

# ---------------------------------------------------------------- median
static func _median(map: RoadMap, key: Vector2i, soups: Dictionary, obbs: Array) -> void:
	var pts := map.median_pts
	for i in map.cell_slot(key, "median"):
		var a := pts[i]
		var b := pts[i + 1]
		var ta := _vec2(pts[maxi(i - 1, 0)], pts[i + 1])
		var tb := _vec2(pts[i], pts[mini(i + 2, pts.size() - 1)])
		var la := _left(ta)
		var lb := _left(tb)
		var s := _soup(soups, "solid")
		s.kind = MeshKit.M_CONCRETE
		var hw := BARRIER_HALF
		var a_l := Vector3(a.x + la.x * hw, a.y, a.z + la.y * hw)
		var a_r := Vector3(a.x - la.x * hw, a.y, a.z - la.y * hw)
		var b_l := Vector3(b.x + lb.x * hw, b.y, b.z + lb.y * hw)
		var b_r := Vector3(b.x - lb.x * hw, b.y, b.z - lb.y * hw)
		# the usual highway barrier profile: a foot, a slope and a narrow upright; the foot is painted in yellow and black blocks
		var paint := Color(0.70, 0.55, 0.16) if i % 2 == 0 else Color(0.16, 0.16, 0.15)
		for side: float in [1.0, -1.0]:
			var steps := [[1.0, -0.35, 1.0, 0.09], [1.0, 0.09, 0.55, 0.36], [0.55, 0.36, 0.30, BARRIER_H]]
			for q in 3:
				var st: Array = steps[q]
				var p0 := Vector3(a.x + la.x * hw * side * float(st[0]), a.y + float(st[1]), a.z + la.y * hw * side * float(st[0]))
				var p1 := Vector3(b.x + lb.x * hw * side * float(st[0]), b.y + float(st[1]), b.z + lb.y * hw * side * float(st[0]))
				var p2 := Vector3(b.x + lb.x * hw * side * float(st[2]), b.y + float(st[3]), b.z + lb.y * hw * side * float(st[2]))
				var p3 := Vector3(a.x + la.x * hw * side * float(st[2]), a.y + float(st[3]), a.z + la.y * hw * side * float(st[2]))
				var lean := 0.0 if q == 0 else (0.45 if q == 1 else 0.12)
				s.quad(p0, p1, p2, p3, Vector3(la.x * side, lean, la.y * side).normalized(), paint if q == 0 else CONCRETE.lightened(0.10))
		var h := Vector3(0, BARRIER_H, 0)
		s.quad(a.lerp(a_l, 0.3) + h, b.lerp(b_l, 0.3) + h, b.lerp(b_r, 0.3) + h, a.lerp(a_r, 0.3) + h, Vector3.UP, CONCRETE.lightened(0.2))
		if i < map.median_bridge.size() and map.median_bridge[i] > 0:
			# the gap between two decks of one structure is closed with a slab so the barrier has something to stand on
			var gap := map.median_gap[i] * 0.5 + 0.6
			var d := Vector3(0, -0.2, 0)
			var gl_a := Vector3(a.x + la.x * gap, a.y, a.z + la.y * gap)
			var gr_a := Vector3(a.x - la.x * gap, a.y, a.z - la.y * gap)
			var gl_b := Vector3(b.x + lb.x * gap, b.y, b.z + lb.y * gap)
			var gr_b := Vector3(b.x - lb.x * gap, b.y, b.z - lb.y * gap)
			s.quad(gl_a + d, gl_b + d, gr_b + d, gr_a + d, Vector3.UP, CONCRETE)
		var t := Vector2(b.x - a.x, b.z - a.z)
		var length := t.length()
		if length > 0.01:
			t /= length
			obbs.append({"id": "med|%d" % i, "cx": (a.x + b.x) * 0.5, "cz": (a.z + b.z) * 0.5, "hx": length * 0.5 + 0.05, "hz": hw,
				"yaw": yaw_of(t), "y0": minf(a.y, b.y) - 0.3, "y1": maxf(a.y, b.y) + BARRIER_H})

static func _vec2(a: Vector3, b: Vector3) -> Vector2:
	var t := Vector2(b.x - a.x, b.z - a.z)
	return t.normalized() if t.length() > 0.0001 else Vector2(0, -1)

# ---------------------------------------------------------------- buildings
# Box on a base height. Corners run round the footprint.
static func box(s: Soup, corners: Array, y0: float, y1: float, wall: Color, roof: Color) -> void:
	var up := Vector3(0, y1 - y0, 0)
	var centre: Vector2 = (Vector2(corners[0]) + Vector2(corners[1]) + Vector2(corners[2]) + Vector2(corners[3])) * 0.25
	for k in 4:
		var p: Vector2 = corners[k]
		var q: Vector2 = corners[(k + 1) % 4]
		var out := Vector3(q.y - p.y, 0, -(q.x - p.x)).normalized()
		if out.dot(Vector3(p.x - centre.x, 0, p.y - centre.y)) < 0.0:
			out = -out                                  # always face outwards, whichever way the footprint runs
		var a := Vector3(p.x, y0, p.y)
		var b := Vector3(q.x, y0, q.y)
		s.quad(a, b, b + up, a + up, out, wall)
	var top := Vector3(0, y1, 0)
	s.quad(Vector3(corners[0].x, 0, corners[0].y) + top, Vector3(corners[1].x, 0, corners[1].y) + top,
		Vector3(corners[2].x, 0, corners[2].y) + top, Vector3(corners[3].x, 0, corners[3].y) + top, Vector3.UP, roof)

# A plastered roadside building with its front towards +z: plinth, piers, shutters or an open dining front under a tin
# awning, windows down the sides, a parapet and the black water tank that every Indian roof seems to have.
static func roadside_building(hx: float, hz: float, h: float, wall: Color, trim: Color, kind: String, seed_: int) -> MeshKit:
	var k := MeshKit.new()
	k.kind = MeshKit.M_PLASTER
	k.box(Vector3(0, h * 0.5, 0), Vector3(hx * 2.0, h, hz * 2.0), wall)
	k.box(Vector3(0, h + 0.28, hz - 0.08), Vector3(hx * 2.0, 0.56, 0.16), wall.lightened(0.08))
	k.box(Vector3(0, h + 0.28, -hz + 0.08), Vector3(hx * 2.0, 0.56, 0.16), wall)
	for sx: float in [-1.0, 1.0]:
		k.box(Vector3(sx * (hx - 0.08), h + 0.28, 0), Vector3(0.16, 0.56, hz * 2.0 - 0.32), wall)
	k.kind = MeshKit.M_CONCRETE
	k.box(Vector3(0, 0.30, 0), Vector3(hx * 2.0 + 0.3, 0.60, hz * 2.0 + 0.3), Color(0.58, 0.56, 0.52))
	k.box(Vector3(0, h + 0.02, 0), Vector3(hx * 2.0 + 0.7, 0.14, hz * 2.0 + 0.7), trim)
	var bays := maxi(int(hx * 2.0 / 3.4), 1)
	var bw := hx * 2.0 / bays
	var dhaba := kind == "dhaba_hall"
	var top := minf(h - 0.7, 3.1)
	for q in bays:
		var x := -hx + bw * (q + 0.5)
		if dhaba:                                       # an open dining hall: dark inside, a low counter wall
			k.kind = MeshKit.M_PLAIN
			k.box(Vector3(x, (0.6 + top) * 0.5, hz + 0.005), Vector3(bw - 0.5, top - 0.6, 0.03), Color(0.13, 0.10, 0.08))
			k.kind = MeshKit.M_PLASTER
			if q % 3 != 1:
				k.box(Vector3(x, 1.0, hz + 0.08), Vector3(bw - 0.5, 0.8, 0.14), trim.lightened(0.12))
		else:
			k.kind = MeshKit.M_SHUTTER
			k.box(Vector3(x, (0.6 + top) * 0.5, hz + 0.02), Vector3(bw - 0.7, top - 0.6, 0.06), [Color("3f6f8f"), Color("7d8a86"), Color("8a4a34"), Color("4f7a5a")][(q + seed_) % 4])
		k.kind = MeshKit.M_PLASTER
		k.box(Vector3(-hx + bw * q, h * 0.5, hz + 0.06), Vector3(0.34, h, 0.14), wall.darkened(0.08))
	k.box(Vector3(hx, h * 0.5, hz + 0.06), Vector3(0.34, h, 0.14), wall.darkened(0.08))
	for sx: float in [-1.0, 1.0]:                       # side windows with sills
		var count := maxi(int(hz * 2.0 / 3.5), 1)
		for q in count:
			var z := -hz + hz * 2.0 * (q + 0.5) / count
			k.kind = MeshKit.M_WINDOW
			k.box(Vector3(sx * (hx + 0.01), h * 0.52, z), Vector3(0.05, 1.15, 1.2), Color(0.16, 0.19, 0.20))
			k.kind = MeshKit.M_CONCRETE
			k.box(Vector3(sx * (hx + 0.12), h * 0.52 + 0.72, z), Vector3(0.30, 0.08, 1.6), Color(0.66, 0.64, 0.6))
	var deep := 3.2 if dhaba else 1.7                 # the tin awning
	k.kind = MeshKit.M_SHEET
	var y0 := top + 0.32
	var y1 := top - 0.10
	k.quad(Vector3(-hx - 0.3, y0, hz), Vector3(hx + 0.3, y0, hz), Vector3(hx + 0.3, y1, hz + deep), Vector3(-hx - 0.3, y1, hz + deep), Vector3(0, 1, 0.12), Color("9aa3a2") if not dhaba else Color("a8563c"))
	k.quad(Vector3(-hx - 0.3, y0 - 0.03, hz), Vector3(hx + 0.3, y0 - 0.03, hz), Vector3(hx + 0.3, y1 - 0.03, hz + deep), Vector3(-hx - 0.3, y1 - 0.03, hz + deep), Vector3(0, -1, -0.12), Color(0.42, 0.42, 0.42))
	k.kind = MeshKit.M_STEEL
	for q in bays + 1:
		k.box(Vector3(-hx + bw * q, y1 * 0.5, hz + deep - 0.1), Vector3(0.09, y1, 0.09), Color("5a6468"))
	k.kind = MeshKit.M_PLASTIC_TANK
	k.lathe(Vector3(hx * 0.45, h + 0.1, -hz * 0.4), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.62, 0.0), Vector2(0.64, 0.5), Vector2(0.62, 1.05), Vector2(0.45, 1.25), Vector2(0.2, 1.3), Vector2(0.2, 1.4), Vector2(0.0, 1.4)]), 12, Color(0.07, 0.07, 0.08), 1)
	k.shade_below(0.0, 1.4, 0.72)
	return k

static func footprint(cx: float, cz: float, hx: float, hz: float, a_en: float) -> Array:
	var eu := Vector2(cos(a_en), -sin(a_en))
	var ev := Vector2(-sin(a_en), -cos(a_en))
	var c := Vector2(cx, cz)
	return [c + eu * hx + ev * hz, c + eu * hx - ev * hz, c - eu * hx - ev * hz, c - eu * hx + ev * hz]

static func _buildings(map: RoadMap, key: Vector2i, soups: Dictionary, obbs: Array) -> void:
	var s := _soup(soups, "solid")
	for bi in map.cell_slot(key, "buildings"):
		var b: Dictionary = map.buildings[bi]
		var c: Array = b["centre"]
		var half: Array = b["half"]
		var a_en := float(b["yaw_en"])
		var y0 := float(b["base"]) - 0.4
		var h := float(b["height"])
		var kind: String = b["kind"]
		var wall := Color(0.86, 0.80, 0.62)
		var roof := Color(0.55, 0.27, 0.20)
		if kind == "fuel":
			wall = Color(0.80, 0.82, 0.82)
			roof = Color(0.35, 0.40, 0.45)
		elif kind == "services":
			wall = Color(0.78, 0.74, 0.70)
			roof = Color(0.38, 0.38, 0.40)
		elif kind == "dhaba_hall":
			wall = Color(0.90, 0.78, 0.50)
			roof = Color(0.58, 0.25, 0.18)
		var hx := float(half[0])
		var hz := float(half[1])
		var kit := TownModels.building(kind, hx, hz, int(b["floors"]), int(b["tint"])) if b.has("floors") else roadside_building(hx, hz, h + 0.4, wall, roof, kind, bi)
		s.add_kit(kit, Transform3D(Basis(Vector3.UP, a_en), Vector3(float(c[0]), y0, float(c[1]))))
		var f := Vector2(cos(a_en), -sin(a_en))
		obbs.append({"id": "bld|%s" % b["id"], "cx": float(c[0]), "cz": float(c[1]), "hx": hx, "hz": hz, "yaw": yaw_of(f), "y0": y0, "y1": y0 + h + 0.8})

# ---------------------------------------------------------------- facility
static func _line(s: Soup, a: Vector2, b: Vector2, y: float, w: float, col: Color) -> void:
	var t := (b - a)
	if t.length() < 0.01:
		return
	var l := _left(t.normalized()) * (w * 0.5)
	s.quad(Vector3(a.x + l.x, y, a.y + l.y), Vector3(b.x + l.x, y, b.y + l.y), Vector3(b.x - l.x, y, b.y - l.y), Vector3(a.x - l.x, y, a.y - l.y), Vector3.UP, col)

static func _facility(map: RoadMap, key: Vector2i, soups: Dictionary) -> void:
	var f: Dictionary = map.facility
	if f.is_empty():
		return
	var ap: Array = f["apron"]
	var cx := 0.0
	var cz := 0.0
	for p in ap:
		cx += float(p[0]) * 0.25
		cz += float(p[1]) * 0.25
	if map.cell_of(cx, cz) != key:
		return
	var s := _soup(soups, "solid")
	var y := float(f["pad_y"])
	var pt: Array = []
	for p in ap:
		pt.append(Vector3(float(p[0]), y + 0.03, float(p[1])))
	s.kind = MeshKit.M_CONCRETE
	s.quad(pt[0], pt[1], pt[2], pt[3], Vector3.UP, Color(0.62, 0.59, 0.54))
	s.kind = MeshKit.M_PLAIN
	for bay in f["bays"]:
		var poly: Array = bay["poly"]
		var q: Array = []
		for p in poly:
			q.append(Vector2(float(p[0]), float(p[1])))
		var ends := [[1, 2], [2, 3], [3, 0]] if bay["kind"] == "angled" else [[0, 1], [1, 2], [2, 3], [3, 0]]
		for pair in ends:
			_line(s, q[pair[0]], q[pair[1]], y + 0.07, 0.14, PAINT)

# ---------------------------------------------------------------- closures (end of the compiled map)
static func _closures(map: RoadMap, key: Vector2i, obbs: Array) -> void:
	for ci in map.cell_slot(key, "closures"):
		var c: Dictionary = map.closures[ci]
		var p: Array = c["pos"]
		var d: Array = c["dir"]
		var dir := Vector2(float(d[0]), float(d[1])).normalized()
		obbs.append({"id": "closure|%d" % ci, "cx": float(p[0]) + dir.x * 1.5, "cz": float(p[2]) + dir.y * 1.5, "hx": 0.4, "hz": float(c["half_w"]),
			"yaw": yaw_of(dir), "y0": float(p[1]) - 0.5, "y1": float(p[1]) + 2.5})
