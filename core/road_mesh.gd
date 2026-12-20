extends RefCounted
# Builds the geometry of one 250 m map cell as plain arrays (no nodes, no GPU resources), so it can run in a worker
# thread. The streamer turns the result into meshes on the main thread. Everything is original low-polygon geometry.
#
# build_cell() returns {"key": Vector2i, "soups": {name: Soup}, "obbs": [ {id, cx, cz, hx, hz, yaw, y0, y1} ]}.
# Soup names: "terrain" and "solid" (vertex colours) and "road|<signature>" (textured strips, see road_mat.gd).
#
# Winding: Godot draws a triangle (a, b, c) front-facing when it looks clockwise; its front normal is (c-a) x (b-a).

const RoadMap = preload("res://core/road_map.gd")
const RoadMat = preload("res://core/road_mat.gd")

const PERIOD := 9.0
const BARRIER_H := 0.9
const BARRIER_HALF := 0.27
const PARAPET_H := 0.95
const DECK_T := 1.3
const LIFT := {"carriageway": 0.0, "road": 0.04, "service": 0.04, "link": 0.06, "access": 0.08, "turnaround": 0.08}
const CONCRETE := Color(0.62, 0.62, 0.60)
const PAINT := Color(0.9, 0.89, 0.82)

class Soup:
	extends RefCounted
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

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
		var ia: int
		var ib: int
		var ic: int
		var id: int
		if front.dot(out) >= 0.0:
			ia = vert(a, out, Vector2.ZERO, col)
			ib = vert(b, out, Vector2.ZERO, col)
			ic = vert(c, out, Vector2.ZERO, col)
			id = vert(d, out, Vector2.ZERO, col)
		else:
			ia = vert(a, out, Vector2.ZERO, col)
			ib = vert(d, out, Vector2.ZERO, col)
			ic = vert(c, out, Vector2.ZERO, col)
			id = vert(b, out, Vector2.ZERO, col)
		tri(ia, ib, ic)
		tri(ia, ic, id)

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_INDEX] = i
		return a

static func _soup(soups: Dictionary, name: String) -> Soup:
	if not soups.has(name):
		soups[name] = Soup.new()
	return soups[name]

static func yaw_of(t: Vector2) -> float:
	return atan2(-t.x, -t.y)               # vehicle convention: forward is (-sin yaw, -cos yaw)

static func build_cell(map: RoadMap, cx: int, cz: int) -> Dictionary:
	var key := Vector2i(cx, cz)
	var soups := {}
	var obbs: Array = []
	_terrain(map, cx, cz, _soup(soups, "terrain"))
	_roads(map, key, soups, obbs)
	_median(map, key, soups, obbs)
	_buildings(map, key, soups, obbs)
	_facility(map, key, soups)
	_closures(map, key, obbs)
	return {"key": key, "soups": soups, "obbs": obbs}

# ---------------------------------------------------------------- terrain
# The Deccan plateau in the dry season: straw-coloured grass with patches of red-brown soil, and green irrigated
# fields in a few places. Game colours (linear numbers), not a survey of the land cover.
static func ground_color(x: float, z: float, nrm: Vector3) -> Color:
	var n1 := sin(x * 0.019 + 1.7) * sin(z * 0.023 + 0.3)
	var n2 := sin(x * 0.071 + z * 0.043)
	var n3 := sin(x * 0.0113 - z * 0.0171 + 2.0) * sin(z * 0.0097 + x * 0.0041)
	var soil := clampf(0.5 + 0.45 * n1 + 0.15 * n2, 0.0, 1.0)
	var c := Color(0.52, 0.43, 0.22).lerp(Color(0.40, 0.22, 0.13), smoothstep(0.55, 0.85, soil))
	c = c.lerp(Color(0.20, 0.36, 0.10), clampf((n3 - 0.15) * 3.0, 0.0, 1.0) * 0.8)
	return c * clampf(1.0 - (1.0 - nrm.y) * 2.0, 0.55, 1.0)

static func _terrain(map: RoadMap, cx: int, cz: int, s: Soup) -> void:
	var n := roundi(map.cell_m / map.t_step)
	var i0 := roundi((cx * map.cell_m - map.t_x0) / map.t_step)
	var j0 := roundi((cz * map.cell_m - map.t_z0) / map.t_step)
	var x0 := cx * map.cell_m
	var z0 := cz * map.cell_m
	var base := s.v.size()
	for j in n + 1:
		for i in n + 1:
			var gi := i0 + i
			var gj := j0 + j
			var hx := map.terrain_at(gi + 1, gj) - map.terrain_at(gi - 1, gj)
			var hz := map.terrain_at(gi, gj + 1) - map.terrain_at(gi, gj - 1)
			var nrm := Vector3(-hx, 2.0 * map.t_step, -hz).normalized()
			var x := x0 + i * map.t_step
			var z := z0 + j * map.t_step
			s.vert(Vector3(x, map.terrain_at(gi, gj), z), nrm, Vector2.ZERO, ground_color(x, z, nrm))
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
	var pl0 := Vector3(a.x + l0.x * wl, a.y + lift, a.z + l0.y * wl)
	var pr0 := Vector3(a.x - l0.x * wr, a.y + lift, a.z - l0.y * wr)
	var pl1 := Vector3(b.x + l1.x * wl, b.y + lift, b.z + l1.y * wl)
	var pr1 := Vector3(b.x - l1.x * wr, b.y + lift, b.z - l1.y * wr)
	var s := _soup(soups, "road|" + RoadMat.signature(e))
	var v0 := cum[si] / PERIOD
	var v1 := cum[si + 1] / PERIOD
	var i0 := s.vert(pl0, Vector3.UP, Vector2(1, v0), Color.WHITE)
	var i1 := s.vert(pl1, Vector3.UP, Vector2(1, v1), Color.WHITE)
	var i2 := s.vert(pr1, Vector3.UP, Vector2(0, v1), Color.WHITE)
	var i3 := s.vert(pr0, Vector3.UP, Vector2(0, v0), Color.WHITE)
	s.tri(i0, i1, i2)
	s.tri(i0, i2, i3)
	if not map.on_bridge(ei, si):
		return
	# Deck: concrete faces below the surface and a parapet along each edge.
	var sc := _soup(soups, "solid")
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
		var t := Vector2(b.x - a.x, b.z - a.z)
		var length := t.length()
		if length > 0.01:
			t /= length
			var mid := (a + b) * 0.5
			var l := _left(t)
			var c := Vector2(mid.x, mid.z) + l * side * (w - inset * 0.5)
			obbs.append({"id": "par|%d|%d|%d" % [ei, si, int(side)], "cx": c.x, "cz": c.y, "hx": length * 0.5 + 0.05, "hz": inset * 0.5,
				"yaw": yaw_of(t), "y0": minf(a.y, b.y) - 0.3, "y1": maxf(a.y, b.y) + PARAPET_H})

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
		var h := Vector3(0, BARRIER_H, 0)
		var hw := BARRIER_HALF
		var a_l := Vector3(a.x + la.x * hw, a.y, a.z + la.y * hw)
		var a_r := Vector3(a.x - la.x * hw, a.y, a.z - la.y * hw)
		var b_l := Vector3(b.x + lb.x * hw, b.y, b.z + lb.y * hw)
		var b_r := Vector3(b.x - lb.x * hw, b.y, b.z - lb.y * hw)
		s.quad(a_l, b_l, b_l + h, a_l + h, Vector3(la.x, 0, la.y), CONCRETE.lightened(0.12))
		s.quad(a_r, b_r, b_r + h, a_r + h, Vector3(-la.x, 0, -la.y), CONCRETE.lightened(0.12))
		s.quad(a_l + h, b_l + h, b_r + h, a_r + h, Vector3.UP, CONCRETE.lightened(0.2))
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
		box(s, footprint(float(c[0]), float(c[1]), hx, hz, a_en), y0, y0 + h + 0.4, wall, roof)
		box(s, footprint(float(c[0]), float(c[1]), hx + 0.6, hz + 0.6, a_en), y0 + h + 0.4, y0 + h + 0.75, roof.darkened(0.15), roof.darkened(0.15))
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
	s.quad(pt[0], pt[1], pt[2], pt[3], Vector3.UP, Color(0.56, 0.55, 0.52))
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
