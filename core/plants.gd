extends RefCounted
# Trees, bushes and grass of India. mesh(species) builds a tree from a textured trunk and a few dozen leaf cards cut from
# textures/foliage.png (100 to 300 triangles). scatter() decides, on a worker thread, which plants stand where in one map
# cell: the map's tree positions with the region's species mix (data/regions.json), a flowering hedge along the median, and
# grass and scrub on the verges. It returns packed MultiMesh rows, so putting them on screen is only a copy.
# Callers: core/road_stream.gd (cells, distant pictures), core/plant_field.gd (the detailed plants near the camera), art.gd.

const RoadMap = preload("res://core/road_map.gd")

const TREES := ["mango", "peepal", "neem", "babul", "coconut", "palmyra", "bamboo", "deodar", "teak_dry", "banana", "eucalyptus", "areca", "hedge", "shrub_tall"]
const GROUND := ["grass_dry", "grass_green", "crop", "scrub", "bush"]
# The side of the square that a species' distant picture covers, in metres (its foot is at the bottom middle).
const PICTURE_M := {"mango": 9.6, "peepal": 12.0, "neem": 9.2, "babul": 9.4, "coconut": 13.0, "palmyra": 12.0, "bamboo": 11.0, "deodar": 15.0,
	"teak_dry": 9.6, "banana": 5.0, "eucalyptus": 15.0, "areca": 11.0, "hedge": 2.2, "shrub_tall": 3.0}
const TREE_BUCKET := 50.0
const GROUND_BUCKET := 25.0
const RASTER := 2.5                         # metres per step of the distance-to-road grid

static var _meshes := {}

# ---------------------------------------------------------------- building one plant
class Build:
	extends RefCounted
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var i := PackedInt32Array()
	var rng := RandomNumberGenerator.new()

	func vert(p: Vector3, nn: Vector3, col: Color, t: Vector2, sway: float) -> int:
		v.append(p)
		n.append(nn.normalized())
		c.append(col)
		uv.append(t)
		uv2.append(Vector2(sway, 0.0))
		return v.size() - 1

	# A tapered round limb through points, bark-textured.
	func limb(pts: PackedVector3Array, r0: float, r1: float, sides: int, tone: Color) -> void:
		var col := Color(tone.r, tone.g, tone.b, 0.0)
		var base := v.size()
		var len := 0.0
		for k in pts.size():
			var d := (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
			var a := d.cross(Vector3.FORWARD if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
			var b := d.cross(a)
			if k > 0:
				len += pts[k].distance_to(pts[k - 1])
			var r := lerpf(r0, r1, float(k) / (pts.size() - 1))
			for j in sides + 1:
				var t := TAU * j / sides
				var o := a * cos(t) + b * sin(t)
				vert(pts[k] + o * r, o, col, Vector2(float(j) / sides * maxf(roundf(r0 * 6.0), 1.0), len * 0.7), 0.0)
		for k in pts.size() - 1:
			for j in sides:
				var q := base + k * (sides + 1) + j
				i.append_array([q, q + sides + 1, q + sides + 2, q, q + sides + 2, q + 1])

	# One picture of the leaf atlas. foot: where the branch starts, up: the way it grows (length is its size), side: half width.
	func card(cell: int, foot: Vector3, up: Vector3, side: Vector3, out0: Vector3, out1: Vector3, low: Color, high: Color, sway: float) -> void:
		var o := Vector2(cell % 4, cell / 4) * 0.25
		var e := 0.004
		var a := vert(foot - side, out0, Color(low.r, low.g, low.b, 1.0), o + Vector2(e, 0.25 - e), sway * 0.3)
		var b := vert(foot + side, out0, Color(low.r, low.g, low.b, 1.0), o + Vector2(0.25 - e, 0.25 - e), sway * 0.3)
		var d := vert(foot + side + up, out1, Color(high.r, high.g, high.b, 1.0), o + Vector2(0.25 - e, e), sway)
		var f := vert(foot - side + up, out1, Color(high.r, high.g, high.b, 1.0), o + Vector2(e, e), sway)
		i.append_array([a, f, d, a, d, b])

	# A long leaf that arches: palm fronds and banana leaves. Two halves, folded along the midrib.
	func frond(cell: int, foot: Vector3, dir: Vector3, length: float, width: float, rise: float, droop: float, fold: float, tone: Color, steps := 3) -> void:
		var side := dir.cross(Vector3.UP).normalized()
		var o := Vector2(cell % 4, cell / 4) * 0.25
		for s: float in [-1.0, 1.0]:
			var prev := -1
			for k in steps + 1:
				var t := float(k) / steps
				var p := foot + dir * length * t + Vector3.UP * (rise * t - droop * t * t) * length
				var edge := p + side * s * width * 0.5 - Vector3.UP * fold * width * 0.5
				var shade := lerpf(0.55, 1.05, t)
				var col := Color(tone.r * shade, tone.g * shade, tone.b * shade, 1.0)
				var nn := (Vector3.UP + side * s * fold * 0.8 + dir * 0.25)
				var m := vert(p, nn, col, o + Vector2(0.125, lerpf(0.246, 0.004, t)), t)
				vert(edge, nn, col, o + Vector2(0.125 + s * 0.121, lerpf(0.246, 0.004, t)), t)
				if prev >= 0:
					i.append_array([prev, m, m + 1, prev, m + 1, prev + 1] if s > 0.0 else [prev, m + 1, m, prev, prev + 1, m + 1])
				prev = m

	# A rounded crown: cards that start inside it and point outwards; dark inside and below, light outside and on top.
	func crown(cell: int, centre: Vector3, radii: Vector3, count: int, size: float, tone: Color) -> void:
		for k in count:
			var y := 1.0 - 2.0 * (float(k) + 0.5) / count
			y = maxf(y, -0.55)
			var th := 2.39996 * k + rng.randf() * 0.5
			var rr := sqrt(maxf(1.0 - y * y, 0.0))
			var d := Vector3(cos(th) * rr, y, sin(th) * rr)
			var up := (d + Vector3(rng.randf_range(-0.35, 0.35), 0.28, rng.randf_range(-0.35, 0.35))).normalized()
			var foot := centre + d * radii * rng.randf_range(0.30, 0.62)
			var side := up.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.3), rng.randf_range(-1, 1)).normalized()).normalized()
			var s := size * rng.randf_range(0.85, 1.2)
			var lit := lerpf(0.62, 1.08, clampf(0.5 + 0.5 * y, 0.0, 1.0)) * rng.randf_range(0.9, 1.08)
			var low := tone * lit * 0.55
			card(cell, foot, up * s, side * s * 0.5, d, d + Vector3.UP * 0.2, low, tone * lit, 1.0)

	func mesh(mat: Material) -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_INDEX] = i
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		if mat != null:
			m.surface_set_material(0, mat)
		return m

static func _bent(foot: Vector3, top: Vector3, bow: Vector3, steps: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in steps + 1:
		var t := float(k) / steps
		out.append(foot.lerp(top, t) + bow * (4.0 * t * (1.0 - t)))
	return out

static func bark_of(species: String) -> String:
	return "bark_palm" if species in ["coconut", "palmyra", "areca", "banana", "eucalyptus", "bamboo"] else "bark"

static func mesh(species: String) -> ArrayMesh:
	if not _meshes.has(species):
		_meshes[species] = _build(species).mesh(null)
	return _meshes[species]

static func _build(species: String) -> Build:
	var b := Build.new()
	b.rng.seed = hash(species)
	var w := Color(1.0, 1.0, 1.0)
	var brown := Color(0.62, 0.52, 0.42)
	match species:
		"mango":
			b.limb(_bent(Vector3.ZERO, Vector3(0.2, 3.2, 0), Vector3(0.12, 0, 0.1), 3), 0.34, 0.2, 7, brown)
			for k in 4:
				var a := TAU * k / 4.0 + 0.4
				b.limb(_bent(Vector3(0.12, 2.2, 0), Vector3(cos(a) * 1.9, 4.4, sin(a) * 1.9), Vector3(0, -0.2, 0), 2), 0.15, 0.05, 4, brown)
			b.crown(0, Vector3(0, 4.7, 0), Vector3(3.6, 2.6, 3.6), 58, 2.5, w)
			b.crown(0, Vector3(0.3, 5.0, 0.2), Vector3(2.0, 1.6, 2.0), 14, 2.4, w * 0.8)
		"peepal":
			b.limb(_bent(Vector3.ZERO, Vector3(0, 4.0, 0), Vector3(0.1, 0, -0.1), 3), 0.55, 0.3, 8, Color(0.8, 0.76, 0.7))
			for k in 5:
				var a := TAU * k / 5.0
				b.limb(_bent(Vector3(0, 2.8, 0), Vector3(cos(a) * 2.8, 6.0, sin(a) * 2.8), Vector3(0, -0.3, 0), 2), 0.22, 0.07, 5, Color(0.78, 0.74, 0.68))
				b.crown(1, Vector3(cos(a) * 2.5, 6.0 + 0.5 * sin(k * 2.0), sin(a) * 2.5), Vector3(2.2, 1.9, 2.2), 15, 2.6, w)
			b.crown(1, Vector3(0, 7.6, 0), Vector3(3.0, 2.2, 3.0), 26, 2.8, w * 1.03)
		"neem":
			b.limb(_bent(Vector3.ZERO, Vector3(-0.2, 3.4, 0.1), Vector3(-0.15, 0, 0), 3), 0.24, 0.14, 6, brown * 0.9)
			for k in 4:
				var a := TAU * k / 4.0 + 1.0
				var tip := Vector3(cos(a) * 1.8, 5.0 + 0.5 * (k % 2), sin(a) * 1.8)
				b.limb(_bent(Vector3(-0.15, 2.5, 0), tip, Vector3(0, -0.2, 0), 2), 0.10, 0.03, 4, brown * 0.9)
				b.crown(2, tip, Vector3(1.7, 1.4, 1.7), 13, 2.2, w)
			b.crown(2, Vector3(0, 6.2, 0), Vector3(2.4, 1.7, 2.4), 24, 2.3, w * 1.05)
		"babul":
			b.limb(_bent(Vector3.ZERO, Vector3(0.5, 2.6, 0.2), Vector3(0.25, 0, -0.15), 3), 0.18, 0.12, 6, brown * 0.7)
			for k in 5:
				var a := TAU * k / 5.0 + 0.3
				var tip := Vector3(0.4 + cos(a) * 2.4, 4.3 + 0.4 * (k % 2), 0.2 + sin(a) * 2.4)
				b.limb(_bent(Vector3(0.45, 2.3, 0.2), tip, Vector3(0, -0.25, 0), 2), 0.09, 0.02, 4, brown * 0.7)
				b.crown(3, tip, Vector3(1.6, 0.7, 1.6), 13, 2.2, w * 1.35)
			b.crown(3, Vector3(0.4, 5.0, 0.2), Vector3(2.4, 0.8, 2.4), 16, 2.2, w * 1.45)
		"coconut", "areca":
			var tall := 9.0 if species == "coconut" else 8.4
			var lean := Vector3(1.1, tall, 0.4) if species == "coconut" else Vector3(0.15, tall, 0.1)
			b.limb(_bent(Vector3.ZERO, lean, Vector3(-0.35, 0, 0) if species == "coconut" else Vector3.ZERO, 5), 0.20 if species == "coconut" else 0.09, 0.12 if species == "coconut" else 0.07, 7, Color(0.62, 0.58, 0.52) if species == "coconut" else Color(0.72, 0.74, 0.62))
			var leaves := 17 if species == "coconut" else 9
			for k in leaves:
				var a := 2.39996 * k
				var t := float(k) / leaves
				var len := (3.9 if species == "coconut" else 2.3) * b.rng.randf_range(0.9, 1.05)
				b.frond(4, lean, Vector3(cos(a), 0, sin(a)) * lerpf(1.0, 0.72, t), len, len * 0.42, lerpf(0.05, 1.0, t), lerpf(0.75, 0.62, t), 0.55, w * lerpf(1.1, 1.45, t))
			if species == "coconut":
				for k in 6:
					var a := TAU * k / 6.0
					b.limb(PackedVector3Array([lean + Vector3(cos(a) * 0.2, -0.38, sin(a) * 0.2), lean + Vector3(cos(a) * 0.24, -0.1, sin(a) * 0.24)]), 0.13, 0.11, 5, Color(0.42, 0.44, 0.18))
		"palmyra":
			b.limb(_bent(Vector3.ZERO, Vector3(0.1, 8.4, 0), Vector3(0.1, 0, 0), 4), 0.24, 0.20, 8, Color(0.42, 0.38, 0.35))
			for k in 26:
				var y := 1.0 - 1.55 * float(k) / 25.0
				var a := 2.39996 * k
				var d := Vector3(cos(a) * sqrt(1.0 - y * y * 0.9), y * 0.95, sin(a) * sqrt(1.0 - y * y * 0.9)).normalized()
				var side := d.cross(Vector3.UP + Vector3(0.01, 0, 0)).normalized().rotated(d, b.rng.randf_range(-1.0, 1.0))
				var tone := w * lerpf(1.0, 1.5, 0.5 + 0.5 * y) if y > -0.35 else Color(0.85, 0.66, 0.42)
				b.card(5, Vector3(0.1, 8.5, 0) + d * 0.1, d * 2.4, side * 1.2, d + Vector3.UP * 0.3, d + Vector3.UP * 0.3, tone * 0.6, tone, 0.5)
		"bamboo":
			for k in 13:
				var a := 2.39996 * k
				var r := 0.25 + 0.05 * k
				var foot := Vector3(cos(a) * r, 0, sin(a) * r)
				var top := foot + Vector3(cos(a) * (1.0 + 0.17 * k), b.rng.randf_range(6.0, 9.0), sin(a) * (1.0 + 0.17 * k))
				b.limb(_bent(foot, top, Vector3(-cos(a), 0, -sin(a)) * 0.6, 3), 0.06, 0.02, 3, Color(0.78, 0.80, 0.42))
				b.crown(6, foot.lerp(top, 0.66), Vector3(1.0, 1.7, 1.0), 4, 2.4, w * 0.9)
				b.crown(6, foot.lerp(top, 0.95), Vector3(0.9, 1.2, 0.9), 5, 2.4, w * 1.05)
		"deodar":
			b.limb(PackedVector3Array([Vector3.ZERO, Vector3(0, 7, 0), Vector3(0, 14.2, 0)]), 0.32, 0.03, 7, brown * 0.85)
			for tier in 13:
				var t := float(tier) / 12.0
				var y := lerpf(1.8, 13.4, t)
				var len := lerpf(3.6, 0.7, pow(t, 0.85))
				var arms := 6 if tier < 9 else 4
				for k in arms:
					var a := TAU * k / arms + tier * 0.7
					var d := Vector3(cos(a), lerpf(-0.12, 0.35, t), sin(a)).normalized()
					for turn: float in [-0.75, 0.75]:
						var side := d.cross(Vector3.UP).normalized().rotated(d, turn + b.rng.randf_range(-0.2, 0.2))
						b.card(7, Vector3(0, y + 0.25, 0), d * len, side * len * 0.46, Vector3.UP + d * 0.6, Vector3.UP * 0.7 + d, w * 0.75, w * lerpf(1.35, 1.6, t), 0.4)
			b.card(7, Vector3(0, 12.8, 0), Vector3(0, 2.1, 0), Vector3(0.5, 0, 0), Vector3.UP, Vector3.UP, w * 0.8, w, 0.4)
			b.card(7, Vector3(0, 12.8, 0), Vector3(0, 2.1, 0), Vector3(0, 0, 0.5), Vector3.UP, Vector3.UP, w * 0.8, w, 0.4)
		"teak_dry":
			b.limb(_bent(Vector3.ZERO, Vector3(0.1, 5.0, 0), Vector3(0.1, 0, 0.05), 3), 0.19, 0.08, 6, Color(0.85, 0.78, 0.68))
			for k in 6:
				var a := TAU * k / 6.0
				b.limb(_bent(Vector3(0.05, 2.6 + 0.35 * k, 0), Vector3(cos(a) * 1.7, 5.0 + 0.3 * k, sin(a) * 1.7), Vector3(0, -0.2, 0), 2), 0.06, 0.02, 4, Color(0.8, 0.74, 0.64))
			b.crown(8, Vector3(0, 5.6, 0), Vector3(2.2, 1.9, 2.2), 26, 2.7, Color(1.15, 1.08, 1.0))
		"banana":
			for s in 3:
				var a := TAU * s / 3.0
				var foot := Vector3(cos(a) * 0.55, 0, sin(a) * 0.55)
				var top := foot + Vector3(cos(a) * 0.15, 1.7 + 0.35 * s, sin(a) * 0.15)
				b.limb(PackedVector3Array([foot, top]), 0.13, 0.08, 6, Color(0.55, 0.62, 0.36))
				for k in 7:
					var d := 2.39996 * k + a
					b.frond(13, top, Vector3(cos(d), 0, sin(d)) * lerpf(0.75, 0.4, k / 6.0), 2.2, 0.95, lerpf(0.55, 1.1, k / 6.0), 0.75, 0.35, w * b.rng.randf_range(0.85, 1.05))
		"eucalyptus":
			b.limb(_bent(Vector3.ZERO, Vector3(0.3, 12.5, 0.1), Vector3(0.18, 0, 0), 4), 0.21, 0.04, 7, Color(1.0, 0.94, 0.86))
			for k in 8:
				var a := 2.39996 * k
				var y := 5.2 + 1.0 * k
				var tip := Vector3(cos(a) * 1.5, y + 1.3, sin(a) * 1.5)
				b.limb(_bent(Vector3(0.15, y, 0), tip, Vector3(0, -0.1, 0), 2), 0.05, 0.02, 4, Color(0.95, 0.9, 0.82))
				b.crown(14, tip, Vector3(1.2, 1.3, 1.2), 9, 2.3, w * 1.4)
			b.crown(14, Vector3(0.3, 13.0, 0.1), Vector3(1.2, 1.4, 1.2), 10, 2.2, w * 1.5)
		"hedge", "shrub_tall", "scrub", "bush":
			var spec: Dictionary = {"hedge": [9, 1.7, 7], "shrub_tall": [15, 2.6, 9], "scrub": [15, 1.05, 5], "bush": [0, 1.2, 6]}
			var s: Array = spec[species]
			for k in int(s[2]):
				var a := 2.39996 * k
				var d := Vector3(cos(a) * 0.45, 1.0, sin(a) * 0.45).normalized()
				var side := d.cross(Vector3(sin(a * 1.7), 0, cos(a * 1.7))).normalized()
				b.card(int(s[0]), Vector3(cos(a), -0.05, sin(a)) * float(s[1]) * 0.10, d * float(s[1]), side * float(s[1]) * 0.55, Vector3(cos(a), 0.6, sin(a)), Vector3(cos(a) * 0.5, 1, sin(a) * 0.5), w * 0.55, w * b.rng.randf_range(0.9, 1.08), 0.5)
		_:                                               # grass and crops: three crossed cards
			var spec: Dictionary = {"grass_dry": [10, 0.62], "grass_green": [11, 0.55], "crop": [12, 0.85]}
			var s: Array = spec[species]
			for k in 3:
				var a := PI * k / 3.0
				var side := Vector3(cos(a), 0, sin(a)) * float(s[1]) * 0.62
				b.card(int(s[0]), Vector3(0, -0.03, 0), Vector3(-sin(a) * 0.08, float(s[1]), cos(a) * 0.08), side, Vector3.UP, Vector3.UP, Color(0.6, 0.6, 0.6), w, 1.0)
	return b

# ---------------------------------------------------------------- where plants stand
# Distance from the paved shoulder of the nearest road, on a 2.5 m grid over one cell (99 where no road is near).
static func road_distance(map: RoadMap, key: Vector2i) -> PackedFloat32Array:
	var m := int(map.cell_m / RASTER) + 1
	var out := PackedFloat32Array()
	out.resize(m * m)
	out.fill(99.0)
	var ox := key.x * map.cell_m
	var oz := key.y * map.cell_m
	var reach := 26.0
	var seen := {}
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for code in map.seg_cells.get(key + Vector2i(dx, dz), PackedInt32Array()):
				if seen.has(code):
					continue
				seen[code] = true
				var e: Dictionary = map.edges[code / RoadMap.SEG_MUL]
				var pts: PackedVector3Array = e["pts"]
				var si: int = code % RoadMap.SEG_MUL
				var ax := pts[si].x - ox
				var az := pts[si].z - oz
				var bx := pts[si + 1].x - ox
				var bz := pts[si + 1].z - oz
				if maxf(ax, bx) < -reach or maxf(az, bz) < -reach or minf(ax, bx) > map.cell_m + reach or minf(az, bz) > map.cell_m + reach:
					continue
				var ex := bx - ax
				var ez := bz - az
				var l2 := maxf(ex * ex + ez * ez, 0.0001)
				var wl := float(e["wl"])
				var wr := float(e["wr"])
				var i0 := maxi(int((minf(ax, bx) - reach) / RASTER), 0)
				var i1 := mini(int((maxf(ax, bx) + reach) / RASTER) + 1, m - 1)
				var j0 := maxi(int((minf(az, bz) - reach) / RASTER), 0)
				var j1 := mini(int((maxf(az, bz) + reach) / RASTER) + 1, m - 1)
				for j in range(j0, j1 + 1):
					var pz := j * RASTER - az
					for i in range(i0, i1 + 1):
						var px := i * RASTER - ax
						var t := clampf((px * ex + pz * ez) / l2, 0.0, 1.0)
						var qx := px - ex * t
						var qz := pz - ez * t
						var d := sqrt(qx * qx + qz * qz) - (wl if ez * px - ex * pz > 0.0 else wr)
						var k := j * m + i
						if d < out[k]:
							out[k] = d
	return out

static func _h(a: int, b: int) -> float:
	return float(absi(hash(a * 92821 + b * 68917)) % 10007) / 10007.0

static func pick(mix: Dictionary, u: float) -> String:
	var total := 0.0
	for k: String in mix:
		total += float(mix[k])
	u *= total
	for k: String in mix:
		u -= float(mix[k])
		if u <= 0.0:
			return k
	return String(mix.keys()[0])

static func _row(into: Dictionary, species: String, bucket: Vector2i, p: Vector3, yaw: float, s: float, sy: float, tint: Color) -> void:
	if not into.has(species):
		into[species] = {}
	var d: Dictionary = into[species]
	var a: PackedFloat32Array = d.get(bucket, PackedFloat32Array())
	var cs := cos(yaw) * s
	var sn := sin(yaw) * s
	a.append_array(PackedFloat32Array([cs, 0.0, sn, p.x, 0.0, sy, 0.0, p.y, -sn, 0.0, cs, p.z, tint.r, tint.g, tint.b, 1.0]))
	d[bucket] = a                              # packed arrays are values in a Dictionary: put the grown one back

static func _tree(out: Dictionary, species: String, p: Vector3, yaw: float, s: float, tint: Color) -> void:
	_row(out["trees"], species, Vector2i(floori(p.x / TREE_BUCKET), floori(p.z / TREE_BUCKET)), p, yaw, s, s, tint)
	var big := s * float(PICTURE_M[species])
	out["far"].append_array(PackedFloat32Array([big, 0.0, 0.0, p.x, 0.0, big, 0.0, p.y, 0.0, 0.0, big, p.z, tint.r, tint.g, tint.b, 1.0, float(TREES.find(species)), 0.0, 0.0, 0.0]))

# Everything that grows in one cell. keeps_out(x, z) is true inside a depot, fuel station or gantry.
static func scatter(map: RoadMap, key: Vector2i, region: Dictionary, dist: PackedFloat32Array, sites) -> Dictionary:
	var out := {"trees": {}, "ground": {}, "far": PackedFloat32Array()}
	var m := int(map.cell_m / RASTER) + 1
	var ox := key.x * map.cell_m
	var oz := key.y * map.cell_m
	var density := float(region["tree_density"])
	var trees_mix: Dictionary = region["trees"]
	for idx in map.cell_slot(key, "trees"):
		var t := idx * 5
		var base := Vector3(map.trees[t], map.trees[t + 1], map.trees[t + 2])
		var copies := int(density) + (1 if _h(idx, 1) < density - floorf(density) else 0)
		for k in copies:
			var p := base
			if k > 0:
				p.x += (_h(idx, 10 + k) - 0.5) * 22.0
				p.z += (_h(idx, 20 + k) - 0.5) * 22.0
				var ci := clampi(int((p.x - ox) / RASTER), 0, m - 1)
				var cj := clampi(int((p.z - oz) / RASTER), 0, m - 1)
				if dist[cj * m + ci] < 4.0:
					continue
				p.y = map.terrain_h(p.x, p.z)
			if sites != null and sites.keeps_out(p.x, p.z):
				continue
			var tone := lerpf(0.84, 1.1, _h(idx, 30 + k))
			_tree(out, pick(trees_mix, _h(idx, 2 + k)), p, _h(idx, 40 + k) * TAU, map.trees[t + 3] * lerpf(0.85, 1.12, _h(idx, 50 + k)), Color(tone * lerpf(0.96, 1.08, _h(idx, 60)), tone, tone * 0.95))
	# the flowering hedge that Indian highways grow along the median
	for i in map.cell_slot(key, "median"):
		if i % 2 == 1 or (i < map.median_bridge.size() and map.median_bridge[i] > 0) or map.median_gap[i] < 2.8:
			continue
		var a := map.median_pts[i]
		var b := map.median_pts[i + 1]
		var d := Vector2(b.x - a.x, b.z - a.z).normalized()
		for s: float in [-1.0, 1.0]:
			if _h(i, int(s) + 5) < 0.12:
				continue
			var p := Vector3((a.x + b.x) * 0.5 + d.y * s * 0.95, (a.y + b.y) * 0.5 - 0.12, (a.z + b.z) * 0.5 - d.x * s * 0.95)
			if sites != null and sites.keeps_out(p.x, p.z):
				continue
			_tree(out, "hedge", p, _h(i, 7) * TAU, lerpf(0.72, 1.05, _h(i, 8 + int(s))), Color.WHITE)
	# verge plants: thick near the road, where they are seen, thinner further out
	var mix: Dictionary = region["ground"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var amount := float(region["ground_density"])
	for j in m - 1:
		for i in m - 1:
			var d := dist[j * m + i]
			if d > 25.0:
				continue
			var want := amount * (1.5 if d < 9.0 else 0.45)
			while rng.randf() < want:
				want -= 1.0
				_verge_plant(out, map, sites, mix, rng, dist, m, ox, oz, i, j)
	return out

static func _verge_plant(out: Dictionary, map: RoadMap, sites, mix: Dictionary, rng: RandomNumberGenerator, dist: PackedFloat32Array, m: int, ox: float, oz: float, i: int, j: int) -> void:
	var x := ox + (i + rng.randf()) * RASTER
	var z := oz + (j + rng.randf()) * RASTER
	# the grid is coarse: read the distance again between its corners
	var fi := (x - ox) / RASTER
	var fj := (z - oz) / RASTER
	var i0 := int(fi)
	var j0 := int(fj)
	var dd := lerpf(lerpf(dist[j0 * m + i0], dist[j0 * m + i0 + 1], fi - i0), lerpf(dist[(j0 + 1) * m + i0], dist[(j0 + 1) * m + i0 + 1], fi - i0), fj - j0)
	if dd < 0.25 or (sites != null and sites.keeps_out(x, z)):
		return
	var species := pick(mix, rng.randf())
	if species == "crop" and dd < 9.0:
		species = "grass_dry"
	var s := rng.randf_range(0.65, 1.25) * (0.75 if dd < 1.2 else 1.0)
	var tone := rng.randf_range(0.8, 1.12)
	_row(out["ground"], species, Vector2i(floori(x / GROUND_BUCKET), floori(z / GROUND_BUCKET)), Vector3(x, map.terrain_h(x, z), z), rng.randf() * TAU, s, s * rng.randf_range(0.8, 1.15), Color(tone, tone, tone * 0.95))
