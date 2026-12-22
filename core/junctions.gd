extends RefCounted
# The tarmac where roads meet. Every road is drawn as its own strip with a soil edge (core/road_mesh.gd), so without this
# the edge of one strip would lie across the next road and leave bars of soil in every junction, slip road and crossing.
#
# build() lays one surface over each place where two different roads touch or overlap, cut from the merged outlines of the
# roads with rounded corners. eval() gives height, lanes and an approximate edge distance at any point; corner() uses it to
# tell RoadGround that a wheel on such a corner still stands on tarmac.
#
# Vertex data for shaders/road.gdshader (junction = true): COLOR.r = (rim + 2) / 6, where rim is RIM_TAR on
# tarmac, RIM_PAINT on paint, and else metres past the paved edge. Where one road clearly runs on through the junction (COLOR.b = 1)
# UV is metres left of and along that road, UV2.x half its paved width and COLOR.g the distance to the nearest road that joins
# it: its lane lines carry on, and its edge line turns into short dashes across the mouth of the side road.
# UV2.y = 1 where all roads here have painted edges. marks() adds the stop lines and zebra crossings.

const RoadMap = preload("res://core/road_map.gd")

const STEP := 2.5
const TILE := 2                        # squares along the side of a tile
const MARGIN := 2.0                    # how far round a tile its shape is worked out
const TOUCH_M := 1.0                   # a tile needs a shared surface when two paved edges in it are about this near
const GAP_M := 1.6                     # strips of soil narrower than this between two roads are paved over
const ARM_M := 26.0                    # how much of each road shapes the corners at a fork
const FINE := 16.0                     # scale for Geometry2D, whose curves are only 0.25 units exact
const RIM_TAR := -1.0
const RIM_PAINT := 4.0
const REACH := 2.6                     # two roads count as touching when both paved edges are this near (the widest shoulder is 2.5 m)
const LEVEL_M := 0.7                   # roads farther apart in height than this pass over each other
const LIFT_M := 0.03
const STRAIGHT_DEG := 6.0              # two pieces of the same road that meet straighter than this need nothing
const PAVED_TO := 0.45                 # the soil starts about here past the paved edge

# True when the two edges are one road running on through a shared node.
static func same_road(map: RoadMap, a: int, b: int) -> bool:
	var ea: Dictionary = map.edges[a]
	var eb: Dictionary = map.edges[b]
	if ea["kind"] == "carriageway" and eb["kind"] == "carriageway":
		return true
	if ea["kind"] != eb["kind"] or ea["pl"] != eb["pl"] or ea["pr"] != eb["pr"]:
		return false
	for fa: bool in [true, false]:                    # leave a at its end (true) or its start, go on into b
		var node: String = ea["to"] if fa else ea["from"]
		for fb: bool in [true, false]:
			if node == String(eb["from"] if fb else eb["to"]) and map.turn_degrees(a, fa, b, fb) < STRAIGHT_DEG:
				return true
	return false

const RANK := {"trunk": 6, "primary": 5, "secondary": 4, "tertiary": 3, "unclassified": 2}

static func rank(e: Dictionary) -> int:
	match String(e["kind"]):
		"carriageway":
			return 10
		"road":
			return int(RANK.get(e["cls"], 2))
		"link":
			return 1
	return 0

# True when the road goes on beyond this end: straight ahead through a junction, or round a bend where only two roads meet.
static func through(map: RoadMap, ei: int, at_start: bool, same: Dictionary) -> bool:
	var key := -(ei * 2 + (1 if at_start else 0)) - 1
	if not same.has(key):
		var node: String = map.edges[ei]["from" if at_start else "to"]
		var there: PackedInt32Array = map.at_node.get(node, PackedInt32Array())
		var yes: bool = map.edges[ei]["kind"] == "carriageway" or there.size() == 2
		for o in there:
			yes = yes or (o != ei and same_road(map, ei, o))
		same[key] = yes
	return same[key]

# One painted line for two edges: the same road, or a plain bend from one into the other.
static func same_line(map: RoadMap, a: int, b: int, same: Dictionary) -> bool:
	var key := (mini(a, b) * RoadMap.SEG_MUL + maxi(a, b)) * 2 + 1 + (1 << 50)
	if not same.has(key):
		var yes := same_road(map, a, b)
		for id: String in [map.edges[a]["from"], map.edges[a]["to"]]:
			if id == map.edges[b]["from"] or id == map.edges[b]["to"]:
				yes = yes or (map.at_node[id].size() == 2 and rank(map.edges[a]) == rank(map.edges[b]))
		same[key] = yes
	return same[key]

# What the roads in `codes` make of the point (x, z): {} when no two different roads meet here, else
# {"d": metres past the joined paved edge, "raw": the same without rounding, "y", "covered": under a strip,
#  "other": distance to the nearest road that is not a carriageway, "nh", "lat", "along"}.
static func eval(map: RoadMap, codes: PackedInt32Array, x: float, z: float, same: Dictionary, always := false) -> Dictionary:
	var ids := PackedInt32Array()
	var best: Array = []                               # per road: [d, y, dw, penalty, dir x, dir z, lat, along]
	for code in codes:
		@warning_ignore("integer_division")
		var ei := code / RoadMap.SEG_MUL
		var si := code % RoadMap.SEG_MUL
		var e: Dictionary = map.edges[ei]
		var pts: PackedVector3Array = e["pts"]
		var a := pts[si]
		var b := pts[si + 1]
		var dx := b.x - a.x
		var dz := b.z - a.z
		var l2 := dx * dx + dz * dz
		if l2 < 0.000001:
			continue
		var u := ((x - a.x) * dx + (z - a.z) * dz) / l2
		var t := clampf(u, 0.0, 1.0)
		var ox := x - a.x - dx * t
		var oz := z - a.z - dz * t
		var dist := sqrt(ox * ox + oz * oz)
		if dist > 14.0:
			continue
		var len_ := sqrt(l2)
		var on_left := ox * dz - oz * dx > 0.0
		var d: float = dist - (e["pl"] if on_left else e["pr"])
		var at := ids.find(ei)
		if at >= 0 and best[at][0] <= d:
			continue
		var over := 0.0                                # metres beyond the very end of the road
		if u < 0.0 and si == 0:
			over = -u * len_
		elif u > 1.0 and si == pts.size() - 2:
			over = (u - 1.0) * len_
		var row := [d, a.y + (b.y - a.y) * t, dist - float(e["wl"] if on_left else e["wr"]), over * 2.0, dx / len_, dz / len_,
			((x - a.x) * dz - (z - a.z) * dx) / len_, float(e["cum"][si]) + u * len_]
		if at >= 0:
			best[at] = row
		else:
			ids.append(ei)
			best.append(row)
	var n := ids.size()
	if n < (1 if always else 2):
		return {}
	var joined := INF
	var raw := INF
	var level := 0.0
	var touch := false
	for i in n:
		for j in range(i + 1, n):
			var p: Array = best[i]
			var q: Array = best[j]
			if p[0] > REACH + 2.0 or q[0] > REACH + 2.0 or absf(p[1] - q[1]) > LEVEL_M:
				continue
			var key := mini(ids[i], ids[j]) * RoadMap.SEG_MUL + maxi(ids[i], ids[j])
			if not same.has(key):
				same[key] = same_road(map, ids[i], ids[j])
			if same[key]:
				continue
			if p[0] < REACH and q[0] < REACH:
				touch = true
			var k := 0.8 + 8.2 * absf(p[4] * q[5] - p[5] * q[4])             # parallel roads barely merge, a right angle gets a round corner
			var dp: float = p[0] + p[3]
			var dq: float = q[0] + q[3]
			var h := maxf(k - absf(dp - dq), 0.0) / k
			var lo: float = minf(p[0], q[0])
			if lo < raw:
				raw = lo
				level = p[1] if p[0] < q[0] else q[1]
			joined = minf(joined, minf(lo, minf(dp, dq) - h * h * k * 0.25))
	if raw == INF:
		if not always:
			return {}
		for p: Array in best:                          # only one road here: its own edge
			if p[0] < raw:
				raw = p[0]
				level = p[1]
		joined = raw
	var out := {"d": joined, "raw": raw, "y": -INF, "covered": false, "touch": touch, "other": 4.0, "on": false, "lat": 0.0, "along": 0.0, "half": 3.5, "lined": 1.0, "painted": true}
	var nearest := INF
	var top := -1                                      # the road that runs on through here, if one clearly does
	var clash := false
	for i in n:
		var p: Array = best[i]
		if absf(p[1] - level) > LEVEL_M:
			continue
		var e: Dictionary = map.edges[ids[i]]
		if p[2] < 0.4:
			out["covered"] = true
			out["y"] = maxf(out["y"], p[1] + float(LIFT[e["kind"]]))
		if p[0] + p[3] < nearest:
			nearest = p[0] + p[3]
			out["painted"] = e["mark"] != "none"
		if e["mark"] == "none":
			if p[0] < 1.2:
				out["lined"] = 0.0
			continue
		if p[0] > REACH + 1.0 or not through(map, ids[i], p[7] < float(e["len"]) * 0.5, same):
			continue
		if top < 0 or rank(e) > rank(map.edges[ids[top]]):
			top = i
			clash = false
		elif rank(e) == rank(map.edges[ids[top]]):
			if not same_line(map, ids[i], ids[top], same):
				clash = true
			elif p[3] < best[top][3] or (p[3] == best[top][3] and p[0] < best[top][0]):
				top = i
	if top >= 0 and not clash:
		out["on"] = true
		out["lat"] = best[top][6]
		out["along"] = best[top][7]
		out["half"] = float(map.edges[ids[top]]["pl"])
		for i in n:
			if i != top and absf(best[i][1] - level) <= LEVEL_M and not same_line(map, ids[i], ids[top], same):
				out["other"] = minf(out["other"], best[i][0])
	if not out["covered"]:
		out["y"] = level + 0.05
	return out

const LIFT := {"carriageway": 0.0, "road": 0.04, "service": 0.04, "link": 0.06, "access": 0.08, "turnaround": 0.08, "street": 0.02}

# Roads whose strips come near the rectangle, from the cell and its neighbours.
static func _near(map: RoadMap, x0: float, z0: float, x1: float, z1: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var seen := {}
	var c0 := map.cell_of(x0 - 8.0, z0 - 8.0)
	var c1 := map.cell_of(x1 + 8.0, z1 + 8.0)
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for code in map.seg_cells.get(Vector2i(cx, cz), PackedInt32Array()):
				if seen.has(code):
					continue
				seen[code] = true
				out.append(code)
	return out

# Adds the junction surfaces of one cell to `s` and returns `dist` (core/plants.gd) with the new tarmac marked as road,
# so that nothing grows through it. Works tile by tile: the paved outlines of the roads in and just round the tile and the
# rounded corners at the forks are merged into one shape, gaps too narrow to be real verges are closed, and that shape is
# cut to the tile. The edge of the tarmac and its white line therefore follow exact curves, not a grid.
static func build(map: RoadMap, key: Vector2i, s, dist: PackedFloat32Array, raster: float) -> PackedFloat32Array:
	var x0 := key.x * map.cell_m
	var z0 := key.y * map.cell_m
	var tile_m := STEP * TILE
	var tiles := roundi(map.cell_m / tile_m)
	# 1. which roads come near which tile
	var by_tile := {}
	for code in _near(map, x0, z0, x0 + map.cell_m, z0 + map.cell_m):
		@warning_ignore("integer_division")
		var e: Dictionary = map.edges[code / RoadMap.SEG_MUL]
		var si := code % RoadMap.SEG_MUL
		if map.on_bridge(code / RoadMap.SEG_MUL, si):
			continue
		var pts: PackedVector3Array = e["pts"]
		var a := Vector2(pts[si].x - x0, pts[si].z - z0)
		var b := Vector2(pts[si + 1].x - x0, pts[si + 1].z - z0)
		var r := maxf(float(e["pl"]), float(e["pr"])) + REACH + 2.0
		var far := r + tile_m * 0.71
		for i in range(maxi(int((minf(a.x, b.x) - r) / tile_m), 0), mini(int((maxf(a.x, b.x) + r) / tile_m), tiles - 1) + 1):
			for j in range(maxi(int((minf(a.y, b.y) - r) / tile_m), 0), mini(int((maxf(a.y, b.y) + r) / tile_m), tiles - 1) + 1):
				var c := Vector2((i + 0.5) * tile_m, (j + 0.5) * tile_m)
				if Geometry2D.get_closest_point_to_segment(c, a, b).distance_squared_to(c) < far * far:
					var id := j * tiles + i
					var arr: PackedInt32Array = by_tile.get(id, PackedInt32Array())
					arr.append(code)
					by_tile[id] = arr
	# 2. the rounded corners, and the tiles each one touches
	var same := {}
	var extra := {}
	for f: Dictionary in _corners(map, key, Vector2(x0, z0)):
		var box := Rect2(f["poly"][0], Vector2.ZERO)
		for p: Vector2 in f["poly"]:
			box = box.expand(p)
		for i in range(maxi(int(floorf((box.position.x - 2.0) / tile_m)), 0), mini(int((box.end.x + 2.0) / tile_m), tiles - 1) + 1):
			for j in range(maxi(int(floorf((box.position.y - 2.0) / tile_m)), 0), mini(int((box.end.y + 2.0) / tile_m), tiles - 1) + 1):
				var id := j * tiles + i
				if not extra.has(id):
					extra[id] = []
				extra[id].append(f)
	# 3. one shape per tile, cut into squares that follow the road's height
	var at := {}                                       # place in the cell (in 2 cm) -> eval() result
	var vert_of := {}
	var m := int(map.cell_m / raster) + 1
	for id: int in by_tile:
		var codes: PackedInt32Array = by_tile[id]
		@warning_ignore("integer_division")
		var tile := Rect2((id % tiles) * tile_m, (id / tiles) * tile_m, tile_m, tile_m)
		var c := tile.get_center() + Vector2(x0, z0)
		var use := _meeting(map, codes, same, c, tile_m * 0.71)
		var round_: Array = extra.get(id, [])
		if use.is_empty() and round_.is_empty():
			continue
		var wide := tile.grow(MARGIN)
		var window := _rect(wide)
		var shape: Array = []
		if use.is_empty():
			use = _level_with(map, codes, c, float(round_[0]["y"]))
		for f: Dictionary in round_:
			for q: PackedVector2Array in Geometry2D.intersect_polygons(f["poly"], window):
				_join(shape, q)
		for piece: PackedVector2Array in _outlines(map, codes, use, Vector2(x0, z0)):
			for q: PackedVector2Array in Geometry2D.intersect_polygons(piece, window):
				_join(shape, q)
		shape = _closed(shape, GAP_M * 0.5)
		for poly: PackedVector2Array in shape:
			var inside := 0.0
			for q: PackedVector2Array in Geometry2D.intersect_polygons(poly, _rect(tile)):
				inside += _area(q)
			if inside < 0.0001:
				continue
			if inside > tile_m * tile_m - 0.01 and _plain(map, codes, _rect(tile), x0, z0, at, same):
				_fill(map, codes, _rect(tile), x0, z0, at, vert_of, same, s)
				for i in TILE:
					for j in TILE:
						var n := roundi((tile.position.y + j * STEP) / raster) * m + roundi((tile.position.x + i * STEP) / raster)
						dist[n] = minf(dist[n], -0.5)
				continue
			for i in TILE:
				for j in TILE:
					var sq := Rect2(tile.position + Vector2(i, j) * STEP, Vector2(STEP, STEP))
					for q: PackedVector2Array in Geometry2D.intersect_polygons(poly, _rect(sq)):
						_fill(map, codes, q, x0, z0, at, vert_of, same, s)
					var g := sq.position
					if Geometry2D.is_point_in_polygon(g + Vector2(0.01, 0.01), poly):
						var n := roundi(g.y / raster) * m + roundi(g.x / raster)
						dist[n] = minf(dist[n], -0.5)
			_edge(map, codes, poly, wide, tile, x0, z0, at, same, s)
	return dist

static func _rect(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])

# The roads of a tile that belong to one junction surface: two different roads side by side at the same height, and
# whatever else runs at that height. Empty when nothing meets here.
static func _meeting(map: RoadMap, codes: PackedInt32Array, same: Dictionary, c: Vector2, half: float) -> PackedInt32Array:
	var by := _spread(map, codes, c)
	var ids: Array = by.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var p: Array = by[ids[i]]
			var q: Array = by[ids[j]]
			if p[0] > TOUCH_M + half or q[0] > TOUCH_M + half or absf(p[1] - q[1]) > LEVEL_M:
				continue
			var key := mini(ids[i], ids[j]) * RoadMap.SEG_MUL + maxi(ids[i], ids[j])
			if not same.has(key):
				same[key] = same_road(map, ids[i], ids[j])
			if not same[key]:
				return _level_with(map, codes, c, (p[1] + q[1]) * 0.5)
	return PackedInt32Array()

# Per road of a tile: [metres from c to its paved edge, its height there].
static func _spread(map: RoadMap, codes: PackedInt32Array, c: Vector2) -> Dictionary:
	var by := {}
	for code in codes:
		@warning_ignore("integer_division")
		var ei := code / RoadMap.SEG_MUL
		var e: Dictionary = map.edges[ei]
		var a: Vector3 = e["pts"][code % RoadMap.SEG_MUL]
		var b: Vector3 = e["pts"][code % RoadMap.SEG_MUL + 1]
		var a2 := Vector2(a.x, a.z)
		var ab := Vector2(b.x, b.z) - a2
		var t := clampf((c - a2).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := (a2 + ab * t).distance_to(c) - maxf(float(e["pl"]), float(e["pr"]))
		if not by.has(ei) or d < by[ei][0]:
			by[ei] = [d, lerpf(a.y, b.y, t)]
	return by

static func _level_with(map: RoadMap, codes: PackedInt32Array, c: Vector2, y: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var by := _spread(map, codes, c)
	for ei: int in by:
		if absf(by[ei][1] - y) <= LEVEL_M:
			out.append(ei)
	return out

# Paved outlines of the listed roads, one per unbroken run of segments, relative to `origin`.
static func _outlines(map: RoadMap, codes: PackedInt32Array, use: PackedInt32Array, origin: Vector2) -> Array:
	var sorted := codes.duplicate()
	sorted.sort()
	var out: Array = []
	var i := 0
	while i < sorted.size():
		var j := i
		while j + 1 < sorted.size() and sorted[j + 1] == sorted[j] + 1:
			j += 1
		@warning_ignore("integer_division")
		var ei := sorted[i] / RoadMap.SEG_MUL
		if use.has(ei):
			out.append(_outline(map, ei, sorted[i] % RoadMap.SEG_MUL, sorted[j] % RoadMap.SEG_MUL + 1, origin))
		i = j + 1
	return out

# Paved outline between two vertices of an edge: the same corner points as the road strip itself.
static func _outline(map: RoadMap, ei: int, i0: int, i1: int, origin: Vector2) -> PackedVector2Array:
	var e: Dictionary = map.edges[ei]
	var pts: PackedVector3Array = e["pts"]
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in range(i0, i1 + 1):
		var t := map.tangent_at(ei, i, true)
		var p := Vector2(pts[i].x, pts[i].z) - origin
		left.append(p + Vector2(t.y, -t.x) * float(e["pl"]))
		right.append(p - Vector2(t.y, -t.x) * float(e["pr"]))
	right.reverse()
	left.append_array(right)
	return left

# Merges `poly` into a list of separate shapes.
static func _join(shape: Array, poly: PackedVector2Array) -> void:
	var cur := poly
	var i := 0
	while i < shape.size():
		var solid: Array = []
		for q: PackedVector2Array in Geometry2D.merge_polygons(shape[i], cur):
			if not Geometry2D.is_polygon_clockwise(q):         # a hole this small inside a junction is paved over
				solid.append(q)
		if solid.size() == 1:
			cur = solid[0]
			shape.remove_at(i)
			i = 0
		else:
			i += 1
	shape.append(cur)

# Grows and shrinks the shapes again by r metres: gaps narrower than 2 r close, their ends and sharp inner corners become round.
static func _closed(shape: Array, r: float) -> Array:
	var up := Transform2D.IDENTITY.scaled(Vector2(FINE, FINE))
	var down := Transform2D.IDENTITY.scaled(Vector2(1.0 / FINE, 1.0 / FINE))
	var grown: Array = []
	for q: PackedVector2Array in shape:
		for g: PackedVector2Array in Geometry2D.offset_polygon(up * q, r * FINE, Geometry2D.JOIN_ROUND):
			if not Geometry2D.is_polygon_clockwise(g):
				_join(grown, g)
	var out: Array = []
	for q: PackedVector2Array in grown:
		for g: PackedVector2Array in Geometry2D.offset_polygon(q, -r * FINE, Geometry2D.JOIN_ROUND):
			if not Geometry2D.is_polygon_clockwise(g):
				out.append(down * g)
	return out

# The rounded corners between neighbouring roads at every fork in or near the cell: [{"poly", "y"}, ...].
static func _corners(map: RoadMap, key: Vector2i, origin: Vector2) -> Array:
	var out: Array = []
	for cx in range(key.x - 1, key.x + 2):
		for cz in range(key.y - 1, key.y + 2):
			for id: String in map.fork_cells.get(Vector2i(cx, cz), []) + map.street_cells.get(Vector2i(cx, cz), []):
				var at: Vector3 = map.nodes[id] if map.nodes.has(id) else map.street_ends[id]
				var p := Vector2(at.x, at.z) - origin
				if p.x < -16.0 or p.y < -16.0 or p.x > map.cell_m + 16.0 or p.y > map.cell_m + 16.0:
					continue
				var arms: Array = []                       # [direction, outline, small road]
				for ei in map.at_node[id]:
					var e: Dictionary = map.edges[ei]
					var pts: PackedVector3Array = e["pts"]
					var cum: PackedFloat32Array = e["cum"]
					var near: int = 0
					for at_start: bool in [true, false]:
						if String(e["from" if at_start else "to"]) != id:
							continue
						var last := pts.size() - 1
						var k := 1
						while k < last and (cum[k] if at_start else float(e["len"]) - cum[last - k]) < ARM_M:
							k += 1
						near = mini(k, 2)
						if map.on_bridge(ei, 0 if at_start else last - 1):
							continue
						var tip := pts[near if at_start else last - near]
						var dir := Vector2(tip.x, tip.z) - origin - p
						arms.append([dir.angle(), _outline(map, ei, 0 if at_start else last - k, k if at_start else last, origin), e["kind"] != "road" and e["kind"] != "link" and e["kind"] != "carriageway"])
				if not map.nodes.has(id):
					out.append_array(_street_mouth(map, arms, p, at.y, origin))
				arms.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
				for i in arms.size():
					var a: Array = arms[i]
					var b: Array = arms[(i + 1) % arms.size()]
					var between := fposmod(b[0] - a[0], TAU)
					if arms.size() < 2 or between < 0.05 or between > PI - 0.12:
						continue
					var r := lerpf(GAP_M * 0.5, 4.0 if a[2] or b[2] else 7.0, smoothstep(deg_to_rad(15.0), deg_to_rad(75.0), between))
					var both: Array = [a[1]]
					_join(both, b[1])
					if both.size() != 1:
						continue
					for g: PackedVector2Array in _closed(both, r):
						for bit: PackedVector2Array in Geometry2D.clip_polygons(g, both[0]):
							if not Geometry2D.is_polygon_clockwise(bit) and _area(bit) > 0.05:
								for fat: PackedVector2Array in Geometry2D.offset_polygon(bit, 0.02, Geometry2D.JOIN_MITER):
									out.append({"poly": fat, "y": at.y})
	return out

# A residential street that opens off the side of a road, away from any fork: both corners in one go.
static func _street_mouth(map: RoadMap, arms: Array, p: Vector2, y: float, origin: Vector2) -> Array:
	var out: Array = []
	var w := p + origin
	var least := INF
	var host := -1
	for code: int in map.seg_cells.get(map.cell_of(w.x, w.y), PackedInt32Array()):
		@warning_ignore("integer_division")
		var ei := code / RoadMap.SEG_MUL
		if map.edges[ei]["kind"] == "street" or map.on_bridge(ei, code % RoadMap.SEG_MUL):
			continue
		var a: Vector3 = map.edges[ei]["pts"][code % RoadMap.SEG_MUL]
		var b: Vector3 = map.edges[ei]["pts"][code % RoadMap.SEG_MUL + 1]
		var d := Geometry2D.get_closest_point_to_segment(w, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(w) - float(map.edges[ei]["pl"])
		if d < least:
			least = d
			host = code
	if host < 0 or least > 1.6:
		return out
	@warning_ignore("integer_division")
	var ei := host / RoadMap.SEG_MUL
	var si := host % RoadMap.SEG_MUL
	var road := _outline(map, ei, maxi(si - 5, 0), mini(si + 6, map.edges[ei]["pts"].size() - 1), origin)
	for a: Array in arms:
		var both: Array = [road]
		_join(both, a[1])
		if both.size() != 1:
			continue
		for g: PackedVector2Array in _closed(both, 3.5):
			for bit: PackedVector2Array in Geometry2D.clip_polygons(g, both[0]):
				if not Geometry2D.is_polygon_clockwise(bit) and _area(bit) > 0.05:
					for fat: PackedVector2Array in Geometry2D.offset_polygon(bit, 0.02, Geometry2D.JOIN_MITER):
						out.append({"poly": fat, "y": y})
	return out

static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return absf(a) * 0.5

static func _look(map: RoadMap, codes: PackedInt32Array, p: Vector2, x0: float, z0: float, at: Dictionary, same: Dictionary) -> Dictionary:
	var k := Vector2i(roundi(p.x * 50.0), roundi(p.y * 50.0))
	if not at.has(k):
		at[k] = eval(map, codes, x0 + p.x, z0 + p.y, same, true)
	return at[k]

# True when one flat piece will do for the whole tile: same road through it, no bend and no change of slope worth showing.
static func _plain(map: RoadMap, codes: PackedInt32Array, q: PackedVector2Array, x0: float, z0: float, at: Dictionary, same: Dictionary) -> bool:
	var v: Array = []
	for p in q:
		v.append(_look(map, codes, p, x0, z0, at, same))
	for i in range(1, 4):
		if v[i]["on"] != v[0]["on"]:
			return false
	return absf(v[0]["y"] + v[2]["y"] - v[1]["y"] - v[3]["y"]) < 0.04 and (not v[0]["on"] or absf(v[0]["lat"] + v[2]["lat"] - v[1]["lat"] - v[3]["lat"]) < 0.08)

static func _vert(v: Dictionary, p: Vector3, rim: float, s) -> int:
	s.uv2.append(Vector2(v["half"], v["lined"]))
	return s.vert(p, Vector3.UP, Vector2(v["lat"], v["along"]), Color((rim + 2.0) / 6.0, clampf((float(v["other"]) + 2.0) / 6.0, 0.0, 1.0), 1.0 if v["on"] else 0.0))

static func _fill(map: RoadMap, codes: PackedInt32Array, q: PackedVector2Array, x0: float, z0: float, at: Dictionary, vert_of: Dictionary, same: Dictionary, s) -> void:
	var order := Geometry2D.triangulate_polygon(q)
	if order.is_empty():
		return
	var v := PackedInt32Array()
	for p in q:
		var k := Vector2i(roundi(p.x * 50.0), roundi(p.y * 50.0))
		if not vert_of.has(k):
			var got := _look(map, codes, p, x0, z0, at, same)
			vert_of[k] = _vert(got, Vector3(x0 + p.x, float(got["y"]) + LIFT_M, z0 + p.y), RIM_TAR, s)
		v.append(vert_of[k])
	for i in range(0, order.size(), 3):
		_tri_up(s, v[order[i]], v[order[i + 1]], v[order[i + 2]])

# Adds a triangle so that it faces up, whatever the order of its corners; one without area is left out.
static func _tri_up(s, a: int, b: int, c: int) -> void:
	var o: Vector3 = s.v[a]
	var up: float = ((s.v[c] as Vector3) - o).cross((s.v[b] as Vector3) - o).y
	if up > 0.00001:
		s.tri(a, b, c)
	elif up < -0.00001:
		s.tri(a, c, b)

# Along the outline inside the tile: the white edge line, and a narrow verge that runs down into the ground.
static func _edge(map: RoadMap, codes: PackedInt32Array, poly: PackedVector2Array, wide: Rect2, tile: Rect2, x0: float, z0: float, at: Dictionary, same: Dictionary, s) -> void:
	var n := poly.size()
	var cut := PackedByteArray()                       # 1 where the outline is only the border of the window
	var normal := PackedVector2Array()                 # out of the tarmac
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		cut.append(1 if (absf(a.x - b.x) < 0.02 and (absf(a.x - wide.position.x) < 0.03 or absf(a.x - wide.end.x) < 0.03))
			or (absf(a.y - b.y) < 0.02 and (absf(a.y - wide.position.y) < 0.03 or absf(a.y - wide.end.y) < 0.03)) else 0)
		normal.append((b - a).orthogonal().normalized())
	if n > 0:
		var mid := (poly[0] + poly[1]) * 0.5 + normal[0] * 0.01
		if Geometry2D.is_point_in_polygon(mid, poly):
			for i in n:
				normal[i] = -normal[i]
	for i in n:
		if cut[i] == 1:
			continue
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var span := _inside(a, b, tile)
		if span.y - span.x < 0.0001:
			continue
		var prev := (i + n - 1) % n
		var next := (i + 1) % n
		var na := normal[i] if cut[prev] == 1 else _mitre(normal[prev], normal[i])
		var nb := normal[i] if cut[next] == 1 else _mitre(normal[i], normal[next])
		var p0 := a.lerp(b, span.x)
		var p1 := a.lerp(b, span.y)
		var n0 := na.lerp(nb, span.x)
		var n1 := na.lerp(nb, span.y)
		var v0 := _look(map, codes, p0, x0, z0, at, same)
		var v1 := _look(map, codes, p1, x0, z0, at, same)
		var y0 := float(v0["y"]) + LIFT_M
		var y1 := float(v1["y"]) + LIFT_M
		var rows: Array = [[0.0, 0.0, 0.0], [0.7, -0.28, 0.7]]                        # [metres out, metres up, rim]
		_band(p0, p1, n0, n1, y0, y1, v0, v1, rows, x0, z0, s)
		if v0["painted"] and v1["painted"]:
			_band(p0, p1, n0, n1, y0 + 0.012, y1 + 0.012, v0, v1, [[-0.335, 0.0, RIM_PAINT], [-0.165, 0.0, RIM_PAINT]], x0, z0, s)

static func _band(p0: Vector2, p1: Vector2, n0: Vector2, n1: Vector2, y0: float, y1: float, v0: Dictionary, v1: Dictionary, rows: Array, x0: float, z0: float, s) -> void:
	var q := PackedInt32Array()
	for e: Array in [[p0, n0, y0, v0, rows[0]], [p1, n1, y1, v1, rows[0]], [p1, n1, y1, v1, rows[1]], [p0, n0, y0, v0, rows[1]]]:
		var p: Vector2 = e[0] + e[1] * float(e[4][0])
		q.append(_vert(e[3], Vector3(x0 + p.x, float(e[2]) + float(e[4][1]), z0 + p.y), e[4][2], s))
	_tri_up(s, q[0], q[1], q[2])                                  # each by itself: a band can fold in a tight corner
	_tri_up(s, q[0], q[2], q[3])

static func _mitre(a: Vector2, b: Vector2) -> Vector2:
	var m := a + b
	var l := m.length()
	return b if l < 0.35 else m / l / maxf(l * 0.5, 0.6)

# The part of a-b inside the rectangle, as fractions (from, to).
static func _inside(a: Vector2, b: Vector2, r: Rect2) -> Vector2:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for w: Array in [[-d.x, a.x - r.position.x], [d.x, r.end.x - a.x], [-d.y, a.y - r.position.y], [d.y, r.end.y - a.y]]:
		if absf(w[0]) < 0.000001:
			if w[1] < 0.0:
				return Vector2.ZERO
		elif w[0] < 0.0:
			t0 = maxf(t0, w[1] / w[0])
		else:
			t1 = minf(t1, w[1] / w[0])
	return Vector2(t0, t1) if t1 > t0 else Vector2.ZERO

# Stop lines where a painted road meets a more important one, and zebra crossings at the crossroads of divided streets.
static func marks(map: RoadMap, key: Vector2i, s) -> void:
	var same := {}
	for id: String in map.fork_cells.get(key, []):
		var arms: Array = []                           # [edge, node at its start]
		for ei in map.at_node[id]:
			if map.edges[ei]["kind"] != "street":
				arms.append([ei, map.edges[ei]["from"] == id])
		if arms.size() < 3:
			continue
		var best := -1
		var strict := true
		var divided := false
		for a: Array in arms:
			var e: Dictionary = map.edges[a[0]]
			divided = divided or (e["kind"] == "road" and bool(e["oneway"]))
			if through(map, a[0], a[1], same):
				if best < 0 or rank(e) > rank(map.edges[best]):
					best = a[0]
					strict = true
				elif rank(e) == rank(map.edges[best]) and not same_line(map, best, a[0], same):
					strict = false
		for a: Array in arms:
			var e: Dictionary = map.edges[a[0]]
			if e["mark"] == "none" or e["kind"] == "carriageway" or (strict and best >= 0 and rank(e) == rank(map.edges[best]) and through(map, a[0], a[1], same)):
				continue
			var top_nh: bool = best >= 0 and map.edges[best]["kind"] == "carriageway"
			if top_nh and e["kind"] == "link":
				continue                               # slip roads merge: the dashes across the mouth are enough
			var walk := _clear_of(map, a, arms)
			if walk < 0.0:
				continue
			var zebra: bool = divided and e["kind"] == "road"
			var room := float(e["len"]) - walk
			if zebra and room > 9.0:
				_zebra(map, a, walk + 0.8, s)
				walk += 4.6
			var toward: bool = not a[1]                # travel along the stored order leads to the junction
			if bool(e["oneway"]) and not toward:
				continue                               # traffic only leaves here
			var half := float(e["pl"]) - 0.35
			var from := -half if bool(e["oneway"]) else 0.12
			if room > 4.0:
				_bar(map, a, walk + 0.5, walk + 0.85, from if toward else -half, half if toward else -from, s)

# How far along the arm its own paving stops touching the other arms; -1 when it is too short for paint.
static func _clear_of(map: RoadMap, arm: Array, arms: Array) -> float:
	var e: Dictionary = map.edges[arm[0]]
	var walk := 2.0
	while walk < minf(34.0, float(e["len"]) - 4.0):
		var f := _frame(map, arm, walk)
		var ok := true
		for o: Array in arms:
			if o[0] == arm[0]:
				continue
			var oe: Dictionary = map.edges[o[0]]
			var pts: PackedVector3Array = oe["pts"]
			for side: float in [-1.0, 1.0]:
				var p: Vector2 = f[0] + f[2] * side * float(e["pl"])
				for i in pts.size() - 1:
					var j := i if o[1] else pts.size() - 2 - i
					var a := Vector2(pts[j].x, pts[j].z)
					var c := Geometry2D.get_closest_point_to_segment(p, a, Vector2(pts[j + 1].x, pts[j + 1].z))
					if c.distance_to(p) < float(oe["pl"]) + 1.6:
						ok = false
						break
					if i > 14:
						break
		if ok:
			return walk
		walk += 0.75
	return -1.0

# [plan position, direction away from the junction, its left in the stored order, height] `walk` metres from the junction.
static func _frame(map: RoadMap, arm: Array, walk: float) -> Array:
	var e: Dictionary = map.edges[arm[0]]
	var pts: PackedVector3Array = e["pts"]
	var cum: PackedFloat32Array = e["cum"]
	var at := walk if arm[1] else float(e["len"]) - walk
	var i := clampi(cum.bsearch(at) - 1, 0, pts.size() - 2)
	var p := pts[i].lerp(pts[i + 1], clampf((at - cum[i]) / maxf(cum[i + 1] - cum[i], 0.001), 0.0, 1.0))
	var t := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).normalized()
	return [Vector2(p.x, p.z), t if arm[1] else -t, Vector2(t.y, -t.x), p.y + float(LIFT[e["kind"]]) + LIFT_M + 0.03]

static func _bar(map: RoadMap, arm: Array, w0: float, w1: float, l0: float, l1: float, s) -> void:
	var a := _frame(map, arm, w0)
	var b := _frame(map, arm, w1)
	var c: Array = []
	for q: Array in [[a, l0], [a, l1], [b, l1], [b, l0]]:
		var p: Vector2 = q[0][0] + q[0][2] * float(q[1])
		c.append(Vector3(p.x, q[0][3], p.y))
	var q := PackedInt32Array()
	for p: Vector3 in c:
		s.uv2.append(Vector2(3.5, 1.0))
		q.append(s.vert(p, Vector3.UP, Vector2.ZERO, Color((RIM_PAINT + 2.0) / 6.0, 1.0, 0.0)))
	if Vector2(c[1].x - c[0].x, c[1].z - c[0].z).cross(Vector2(c[2].x - c[0].x, c[2].z - c[0].z)) < 0.0:
		q.reverse()
	_tri_up(s, q[0], q[1], q[2])
	_tri_up(s, q[0], q[2], q[3])

static func _zebra(map: RoadMap, arm: Array, walk: float, s) -> void:
	var half := float(map.edges[arm[0]]["pl"]) - 0.3
	var x := -half
	while x < half - 0.3:
		_bar(map, arm, walk, walk + 3.0, x, minf(x + 0.5, half), s)
		x += 1.0

# The tarmac of a junction corner under a wheel that is on no road strip: {"y"} or {}.
static func corner(map: RoadMap, x: float, z: float) -> Dictionary:
	var v := eval(map, near_codes(map, x, z), x, z, {})
	return {"y": float(v["y"])} if not v.is_empty() and float(v["d"]) < PAVED_TO + 0.35 else {}

# The road segments within about 14 m of (x, z).
static func near_codes(map: RoadMap, x: float, z: float) -> PackedInt32Array:
	var codes := PackedInt32Array()
	for code in _near(map, x, z, x, z):
		@warning_ignore("integer_division")
		var pts: PackedVector3Array = map.edges[code / RoadMap.SEG_MUL]["pts"]
		var a := pts[code % RoadMap.SEG_MUL]
		var b := pts[code % RoadMap.SEG_MUL + 1]
		if maxf(a.x, b.x) > x - 14.0 and minf(a.x, b.x) < x + 14.0 and maxf(a.z, b.z) > z - 14.0 and minf(a.z, b.z) < z + 14.0:
			codes.append(code)
	return codes
