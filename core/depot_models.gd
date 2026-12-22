extends RefCounted
# The freight depots of the long map: a market yard, a rice mill, a warehouse, a factory, a cement works and a cold store,
# each in a walled yard with a security shed, a concrete apron along the road and goods standing about. Original
# low-polygon shapes, one draw call per depot. Local frame as in site_models.gd: the front faces -z, the road runs along x
# at z = -road_z. Caller: core/road_sites.gd.
#
# build() returns {"mesh", "labels", "boxes": [[x, z, half x, half z, height], ...]} (boxes are what a truck can hit).

const MeshKit = preload("res://core/mesh_kit.gd")
const SiteModels = preload("res://core/site_models.gd")

const CONCRETE := Color("b3afa3")
const STEEL := Color("7d8386")
const ROOF := Color("8fa3ab")
const DARK := Color("26282a")
const YARD_X := 21.0                 # half the yard's width
const YARD_B := 11.0                 # its back wall

static func build(kind: String, wall: Color, trim: Color, road_z: float) -> Dictionary:
	if kind == "warehouse":
		var w := SiteModels.warehouse(trim, wall)
		var kw := MeshKit.new()
		_yard(kw, wall, trim, road_z)
		kw.shade_below(-0.3, 1.2, 0.75)
		return {"mesh": w["mesh"], "extra": kw.to_mesh(SiteModels.material()), "labels": w["labels"], "boxes": [[0.0, 0.0, 10.1, 6.1, 9.0], [0.0, -7.1, 10.0, 1.1, 1.4], [12.0, -1.0, 1.9, 2.6, 4.0]] + _yard_boxes(road_z)}
	var k := MeshKit.new()
	var labels: Array = []
	var boxes: Array = []
	match kind:
		"mandi":
			_mandi(k, labels, boxes, wall, trim)
		"mill":
			_mill(k, labels, boxes, wall, trim)
		"factory":
			_factory(k, labels, boxes, wall, trim)
		"cement":
			_cement(k, labels, boxes, wall, trim)
		_:
			_cold(k, labels, boxes, wall, trim)
	_yard(k, wall, trim, road_z)
	k.shade_below(-0.3, 2.0, 0.74)
	return {"mesh": k.to_mesh(SiteModels.material()), "labels": labels, "boxes": boxes + _yard_boxes(road_z)}

static func _yard_boxes(road_z: float) -> Array:
	return [[-YARD_X, (YARD_B - road_z + 9.0) * 0.5, 0.2, (YARD_B + road_z - 9.0) * 0.5, 2.4], [YARD_X, (YARD_B - road_z + 9.0) * 0.5, 0.2, (YARD_B + road_z - 9.0) * 0.5, 2.4],
		[0.0, YARD_B, YARD_X, 0.2, 2.4], [-YARD_X + 2.4, -road_z + 13.0, 1.3, 1.5, 3.0]]

# Painted compound walls on three sides with pillars, the security shed, a pole lamp, pallets and drums.
static func _yard(k: MeshKit, wall: Color, trim: Color, road_z: float) -> void:
	var z0 := -road_z + 9.0
	k.kind = MeshKit.M_PLASTER
	var lower := trim.lerp(Color("7a6a58"), 0.45)
	for s: float in [-1.0, 1.0]:
		var ln := YARD_B - z0
		k.box(Vector3(s * YARD_X, 0.75, (YARD_B + z0) * 0.5), Vector3(0.22, 2.7, ln), wall.darkened(0.06))
		k.box(Vector3(s * YARD_X, 0.0, (YARD_B + z0) * 0.5), Vector3(0.26, 1.2, ln), lower)
		for j in 6:
			k.box(Vector3(s * YARD_X, 0.85, z0 + j * ln / 5.0), Vector3(0.42, 2.95, 0.42), wall.lightened(0.05))
	k.box(Vector3(0, 0.75, YARD_B), Vector3(YARD_X * 2.0, 2.7, 0.22), wall.darkened(0.06))
	k.kind = MeshKit.M_CONCRETE
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(s * YARD_X, 2.14, (YARD_B + z0) * 0.5), Vector3(0.34, 0.10, YARD_B - z0), CONCRETE)
	var g := Vector3(-YARD_X + 2.4, 0.0, -road_z + 13.0)                      # security shed at the entrance, its flat roof and window
	k.kind = MeshKit.M_PLASTER
	k.box(g + Vector3(0, 1.1, 0), Vector3(2.4, 2.9, 2.8), Color("e9e2cd"))
	k.box(g + Vector3(0, 0.1, 0), Vector3(2.46, 1.0, 2.86), trim)
	k.kind = MeshKit.M_CONCRETE
	k.box(g + Vector3(0, 2.62, 0), Vector3(3.1, 0.14, 3.5), CONCRETE)
	k.kind = MeshKit.M_WINDOW
	k.quad(g + Vector3(-0.7, 1.0, -1.42), g + Vector3(0.7, 1.0, -1.42), g + Vector3(0.7, 2.0, -1.42), g + Vector3(-0.7, 2.0, -1.42), Vector3.FORWARD, Color("22303a"))
	k.quad(g + Vector3(1.22, 1.0, -0.8), g + Vector3(1.22, 1.0, 0.4), g + Vector3(1.22, 2.0, 0.4), g + Vector3(1.22, 2.0, -0.8), Vector3.RIGHT, Color("22303a"))
	k.kind = MeshKit.M_STEEL                                                   # a yard lamp
	k.tube(PackedVector3Array([Vector3(YARD_X - 1.2, -0.4, z0 + 1.0), Vector3(YARD_X - 1.2, 6.8, z0 + 1.0), Vector3(YARD_X - 1.2, 7.2, z0 + 0.1)]), 0.07, 8, STEEL)
	k.kind = MeshKit.M_LAMP
	k.bevel_box(Vector3(YARD_X - 1.2, 7.18, z0 - 0.2), Vector3(0.30, 0.09, 0.6), 0.03, Color("f4e7c0"))
	pallets(k, Vector3(YARD_X - 3.4, -0.1, -1.6), 5)
	pallets(k, Vector3(YARD_X - 3.4, -0.1, -3.2), 3)
	pallets(k, Vector3(YARD_X - 5.0, -0.1, -2.4), 4)

static func pallets(k: MeshKit, at: Vector3, n: int) -> void:
	k.kind = MeshKit.M_PLANKS
	for j in n:
		var y := at.y + 0.16 * j
		for q in 3:
			k.box(at + Vector3(-0.5 + 0.5 * q, 0.05 + y - at.y, 0), Vector3(0.09, 0.09, 1.0), Color("8f7450"))
		for q in 4:
			k.box(at + Vector3(0, 0.115 + y - at.y, -0.42 + 0.28 * q), Vector3(1.15, 0.03, 0.16), Color("b0926a"))

static func sacks(k: MeshKit, at: Vector3, nx: int, ny: int, col: Color) -> void:
	k.kind = MeshKit.M_PLASTER
	for y in ny:
		for x in nx - int(y * 0.5):
			k.bevel_box(at + Vector3(0.80 * x + 0.40 * float(y % 2), 0.16 + 0.27 * y, 0.03 * sin(x * 2.1 + y)), Vector3(0.78, 0.27, 0.50), 0.09, col.darkened(0.05 * float((x * 3 + y) % 3)))

static func _board(k: MeshKit, labels: Array, at: Vector3, w: float, col: Color) -> void:
	k.kind = MeshKit.M_SIGN
	k.bevel_box(at, Vector3(w, 1.05, 0.16), 0.03, col)
	labels.append({"text": "", "pos": at + Vector3(0, 0, -0.11), "size": 0.92, "col": Color("fff7df"), "flat": false, "tag": "name"})

static func _gable(k: MeshKit, hx: float, hz: float, y0: float, y1: float, col: Color) -> void:
	k.kind = MeshKit.M_SHEET
	for s: float in [-1.0, 1.0]:
		var out := Vector3(0, hz, s * (y1 - y0)).normalized()
		k.quad(Vector3(-hx, y0, s * hz), Vector3(hx, y0, s * hz), Vector3(hx, y1, 0), Vector3(-hx, y1, 0), out, col)
		k.quad(Vector3(-hx, y0 - 0.05, s * hz), Vector3(hx, y0 - 0.05, s * hz), Vector3(hx, y1 - 0.05, 0), Vector3(-hx, y1 - 0.05, 0), -out, col.darkened(0.45))

# An auction platform under a high tin roof on steel posts, stacked with sacks and heaps.
static func _mandi(k: MeshKit, labels: Array, boxes: Array, wall: Color, trim: Color) -> void:
	k.kind = MeshKit.M_CONCRETE
	k.box(Vector3(0, 0.25, 0), Vector3(30.0, 1.5, 11.0), CONCRETE)
	_gable(k, 16.2, 7.4, 5.4, 7.6, ROOF)
	k.kind = MeshKit.M_STEEL
	for i in 7:
		var x := -15.0 + 5.0 * i
		for z: float in [-5.2, 5.2]:
			k.box(Vector3(x, 3.2, z), Vector3(0.24, 4.5, 0.24), trim)
		k.tube(PackedVector3Array([Vector3(x, 5.45, -7.2), Vector3(x, 7.5, 0), Vector3(x, 5.45, 7.2)]), 0.06, 5, STEEL)
		k.tube(PackedVector3Array([Vector3(x, 5.45, -7.2), Vector3(x, 5.45, 7.2)]), 0.05, 5, STEEL)
	_board(k, labels, Vector3(0, 6.0, -7.5), 14.6, trim)
	for r in 3:
		sacks(k, Vector3(-13.0 + 9.2 * r, 1.0, -3.9 + 0.8 * float(r % 2)), 7, 5 - r, [Color("c8b48a"), Color("a98f63"), Color("d2cbb8")][r])
	sacks(k, Vector3(-12.0, 1.0, 1.0), 9, 4, Color("bda87c"))
	sacks(k, Vector3(2.0, 1.0, 2.2), 9, 6, Color("c8b48a"))
	k.kind = MeshKit.M_PLASTER
	for q in 3:                                                                # heaps of grain and onions on the floor
		k.blob(Vector3(9.0 + 1.6 * (q % 2), 1.0, -3.2 + 2.0 * q), Vector3(1.5, 0.75, 1.3), 12, 5, [Color("d3a344"), Color("9c4a58"), Color("cfa54e")][q])
	boxes.append([0.0, 0.0, 15.0, 5.5, 8.0])

static func _shed(k: MeshKit, c: Vector3, hx: float, hz: float, h: float, wall: Color, trim: Color, doors: int) -> void:
	k.kind = MeshKit.M_CONCRETE
	k.box(c + Vector3(0, -0.2, 0), Vector3(hx * 2.0 + 0.8, 1.1, hz * 2.0 + 0.8), CONCRETE.darkened(0.12))
	k.kind = MeshKit.M_PLASTER
	k.box(c + Vector3(0, h * 0.5 + 0.2, 0), Vector3(hx * 2.0, h, hz * 2.0), wall)
	k.box(c + Vector3(0, 0.85, 0), Vector3(hx * 2.0 + 0.06, 1.1, hz * 2.0 + 0.06), trim.lerp(Color("6a625a"), 0.45))
	for j in doors:
		var x := -hx + hx * 2.0 * (j + 0.5) / doors
		k.kind = MeshKit.M_SHUTTER
		k.box(c + Vector3(x, 2.1, -hz - 0.05), Vector3(minf(3.2, hx * 1.5 / doors), 3.6, 0.1), Color("7f8f96") if j % 2 == 0 else trim.lightened(0.2))
		k.kind = MeshKit.M_CONCRETE
		k.box(c + Vector3(x, 4.02, -hz - 0.14), Vector3(minf(3.8, hx * 1.7 / doors), 0.2, 0.5), CONCRETE)
	k.kind = MeshKit.M_WINDOW
	for j in doors * 2:
		var x := -hx + hx * 2.0 * (j + 0.5) / (doors * 2)
		k.quad(c + Vector3(x - 0.55, h - 1.1, -hz - 0.02), c + Vector3(x + 0.55, h - 1.1, -hz - 0.02), c + Vector3(x + 0.55, h - 0.4, -hz - 0.02), c + Vector3(x - 0.55, h - 0.4, -hz - 0.02), Vector3.FORWARD, Color("26343c"))

static func _silo(k: MeshKit, at: Vector3, r: float, h: float, legs: float, col: Color) -> void:
	k.kind = MeshKit.M_SHEET
	k.lathe(at, PackedVector2Array([Vector2(0.18, legs - r * 0.9), Vector2(r, legs), Vector2(r, legs + h), Vector2(r * 0.25, legs + h + r * 0.55), Vector2(0.0, legs + h + r * 0.58)]), 20, col, 1)
	k.kind = MeshKit.M_STEEL
	for j in 6:
		var a := TAU * (j + 0.5) / 6.0
		k.tube(PackedVector3Array([at + Vector3(cos(a) * r * 0.96, -0.5, sin(a) * r * 0.96), at + Vector3(cos(a) * r * 0.96, legs + 0.6, sin(a) * r * 0.96)]), 0.12, 6, STEEL)
	for y: float in [legs + 0.05, legs + h * 0.5, legs + h - 0.05]:
		k.lathe(at, PackedVector2Array([Vector2(r + 0.05, y - 0.06), Vector2(r + 0.05, y + 0.06)]), 20, col.darkened(0.2), 1)
	k.tube(PackedVector3Array([at + Vector3(r + 0.15, 0.0, -0.3), at + Vector3(r + 0.15, legs + h + 0.8, -0.3)]), 0.035, 5, STEEL)
	k.tube(PackedVector3Array([at + Vector3(r + 0.15, 0.0, 0.3), at + Vector3(r + 0.15, legs + h + 0.8, 0.3)]), 0.035, 5, STEEL)

# A tall milling block, a store beside it, two grain bins and a brick chimney.
static func _mill(k: MeshKit, labels: Array, boxes: Array, wall: Color, trim: Color) -> void:
	_shed(k, Vector3(-6.5, 0, 0.5), 8.5, 5.5, 5.0, wall, trim, 4)
	k.kind = MeshKit.M_SHEET
	k.quad(Vector3(-15.4, 5.5, -5.6), Vector3(2.4, 5.5, -5.6), Vector3(2.4, 6.9, 6.4), Vector3(-15.4, 6.9, 6.4), Vector3(0, 1, -0.12), ROOF)
	k.kind = MeshKit.M_PLASTER
	k.box(Vector3(5.5, 5.4, 1.0), Vector3(7.0, 10.8, 8.0), wall.lightened(0.05))
	for y: float in [3.7, 7.2, 10.8]:
		k.box(Vector3(5.5, y, 1.0), Vector3(7.3, 0.22, 8.3), trim)
	k.kind = MeshKit.M_WINDOW
	for f in 3:
		for q in 3:
			k.quad(Vector3(3.0 + q * 2.0, 1.8 + f * 3.5, -3.02), Vector3(4.0 + q * 2.0, 1.8 + f * 3.5, -3.02), Vector3(4.0 + q * 2.0, 3.1 + f * 3.5, -3.02), Vector3(3.0 + q * 2.0, 3.1 + f * 3.5, -3.02), Vector3.FORWARD, Color("26343c"))
	_silo(k, Vector3(12.6, 0, -0.6), 2.1, 6.5, 2.6, Color("b9c0c2"))
	_silo(k, Vector3(12.6, 0, 4.6), 2.1, 6.5, 2.6, Color("adb5b8"))
	k.kind = MeshKit.M_TILES
	k.lathe(Vector3(16.6, 0, 7.6), PackedVector2Array([Vector2(1.05, -0.5), Vector2(0.62, 15.0), Vector2(0.74, 15.0), Vector2(0.74, 15.6), Vector2(0.0, 15.6)]), 14, Color("9a5a42"), 1)
	k.kind = MeshKit.M_STEEL
	k.tube(PackedVector3Array([Vector3(9.0, 9.8, 1.0), Vector3(12.6, 10.4, -0.6)]), 0.22, 8, STEEL)
	k.tube(PackedVector3Array([Vector3(9.0, 9.8, 1.0), Vector3(12.6, 10.4, 4.6)]), 0.22, 8, STEEL)
	_board(k, labels, Vector3(-6.5, 5.1, -5.2), 13.8, trim)
	sacks(k, Vector3(-13.6, 0.1, -6.1), 6, 4, Color("d6d0be"))
	boxes.append_array([[-6.5, 0.5, 8.7, 5.7, 7.0], [5.5, 1.0, 3.7, 4.2, 11.0], [12.6, 2.0, 2.3, 5.0, 11.0], [16.6, 7.6, 1.1, 1.1, 15.0]])

# A long shed with a saw-tooth roof, a side wing, pipes and a steel chimney.
static func _factory(k: MeshKit, labels: Array, boxes: Array, wall: Color, trim: Color) -> void:
	_shed(k, Vector3(-2.0, 0, 1.0), 14.0, 6.0, 5.6, wall, trim, 5)
	for j in 7:
		var x0 := -16.0 + 4.0 * j
		k.kind = MeshKit.M_SHEET
		k.quad(Vector3(x0, 5.8, -5.1), Vector3(x0, 5.8, 7.1), Vector3(x0 + 4.0, 7.6, 7.1), Vector3(x0 + 4.0, 7.6, -5.1), Vector3(-0.41, 0.91, 0), ROOF)
		k.kind = MeshKit.M_WINDOW
		k.quad(Vector3(x0 + 4.0, 5.8, -5.1), Vector3(x0 + 4.0, 5.8, 7.1), Vector3(x0 + 4.0, 7.6, 7.1), Vector3(x0 + 4.0, 7.6, -5.1), Vector3.RIGHT, Color("5f7a86"))
		k.kind = MeshKit.M_PLASTER
		for z: float in [-5.1, 7.1]:
			k.tri(Vector3(x0, 5.8, z), Vector3(x0 + 4.0, 5.8, z), Vector3(x0 + 4.0, 7.6, z), Vector3(0, 0, signf(z)), wall)
	k.kind = MeshKit.M_STEEL
	k.lathe(Vector3(15.6, 0, 5.0), PackedVector2Array([Vector2(0.7, -0.5), Vector2(0.55, 13.0), Vector2(0.62, 13.0), Vector2(0.62, 13.4), Vector2(0.0, 13.4)]), 14, Color("a6adb0"), 1)
	k.tube(PackedVector3Array([Vector3(12.0, 4.6, 3.0), Vector3(13.6, 4.6, 3.0), Vector3(15.6, 4.6, 5.0)]), 0.28, 8, STEEL)
	k.kind = MeshKit.M_PAINT
	for j in 3:                                                                # gas or paint tanks on a cradle, bundles of bar
		k.lathe(Vector3(14.2, 1.1, -3.6 + 1.5 * j), PackedVector2Array([Vector2(0.0, -1.5), Vector2(0.55, -1.4), Vector2(0.6, -1.2), Vector2(0.6, 1.2), Vector2(0.55, 1.4), Vector2(0.0, 1.5)]), 14, [Color("c9ced0"), trim, Color("c9ced0")][j], 0)
	k.kind = MeshKit.M_STEEL
	for j in 14:
		k.tube(PackedVector3Array([Vector3(-15.5, 0.25 + 0.11 * float(j % 3), -7.4 + 0.09 * j), Vector3(-7.0, 0.25 + 0.11 * float(j % 3), -7.4 + 0.09 * j)]), 0.045, 5, Color("6e5a4e"))
	_board(k, labels, Vector3(-2.0, 5.25, -5.2), 14.6, trim)
	boxes.append_array([[-2.0, 1.0, 14.2, 6.2, 8.0], [14.6, 0.5, 1.8, 5.6, 5.0], [-11.2, -6.8, 4.4, 0.9, 1.0]])

# Four cement silos on legs, a covered conveyor to a bagging shed, and heaps of crushed stone and sand.
static func _cement(k: MeshKit, labels: Array, boxes: Array, wall: Color, trim: Color) -> void:
	for j in 3:
		_silo(k, Vector3(4.4 + 5.0 * j, 0, 2.6), 2.2, 8.5, 4.2, Color("bdbbb3") if j != 1 else trim.lerp(Color("bdbbb3"), 0.35))
	_shed(k, Vector3(-8.6, 0, 1.0), 7.0, 5.0, 5.2, wall, trim, 3)
	k.kind = MeshKit.M_SHEET
	k.quad(Vector3(-16.0, 5.6, -4.4), Vector3(-1.2, 5.6, -4.4), Vector3(-1.2, 6.9, 6.6), Vector3(-16.0, 6.9, 6.6), Vector3(0, 1, -0.12), ROOF)
	k.kind = MeshKit.M_STEEL
	var a := Vector3(-4.0, 6.6, 2.6)
	var b := Vector3(14.6, 14.6, 2.6)
	for s: float in [-0.6, 0.6]:
		for y: float in [0.0, 1.3]:
			k.tube(PackedVector3Array([a + Vector3(0, y, s), b + Vector3(0, y, s)]), 0.07, 5, STEEL)
	for j in 9:
		var p := a.lerp(b, j / 8.0)
		k.box(p + Vector3(0, 0.65, 0), Vector3(0.09, 1.3, 1.3), trim)
	k.kind = MeshKit.M_SHEET
	k.quad(a + Vector3(0, 1.4, -0.7), b + Vector3(0, 1.4, -0.7), b + Vector3(0, 1.4, 0.7), a + Vector3(0, 1.4, 0.7), Vector3(-0.39, 0.92, 0), ROOF.darkened(0.1))
	k.kind = MeshKit.M_CONCRETE
	k.blob(Vector3(6.0, -0.2, -5.0), Vector3(3.6, 1.7, 2.3), 14, 6, Color("86837d"))
	k.blob(Vector3(13.4, -0.2, -5.2), Vector3(3.2, 1.4, 2.1), 14, 6, Color("b89a6a"))
	_board(k, labels, Vector3(-8.6, 5.0, -4.2), 13.6, trim)
	sacks(k, Vector3(-15.0, 0.1, -5.0), 7, 5, Color("b7b3a8"))
	boxes.append_array([[-8.6, 1.0, 7.2, 5.2, 7.0], [9.4, 2.6, 7.4, 2.4, 14.0], [6.0, -5.0, 3.0, 1.9, 1.6], [13.4, -5.2, 2.6, 1.7, 1.4]])

# A white insulated block with cooling units on the roof and dock doors with black seals.
static func _cold(k: MeshKit, labels: Array, boxes: Array, wall: Color, trim: Color) -> void:
	k.kind = MeshKit.M_CONCRETE
	k.box(Vector3(0, 0.2, -0.6), Vector3(27.0, 1.5, 14.0), CONCRETE)
	k.kind = MeshKit.M_SHEET
	k.box(Vector3(0, 4.3, 0.8), Vector3(26.0, 6.9, 11.0), wall)
	k.kind = MeshKit.M_PAINT
	k.box(Vector3(0, 6.9, 0.8), Vector3(26.1, 0.5, 11.1), trim)
	k.box(Vector3(0, 7.85, 0.8), Vector3(26.2, 0.2, 11.2), trim.darkened(0.25))
	for j in 5:
		var x := -9.6 + 4.8 * j
		k.kind = MeshKit.M_RUBBER
		k.bevel_box(Vector3(x, 2.55, -4.78), Vector3(3.3, 3.5, 0.24), 0.08, DARK)
		k.kind = MeshKit.M_SHUTTER
		k.box(Vector3(x, 2.35, -4.92), Vector3(2.5, 2.8, 0.06), Color("d8dcdc"))
		k.kind = MeshKit.M_RUBBER
		for s: float in [-1.0, 1.0]:
			k.box(Vector3(x + s * 0.8, 0.72, -7.68), Vector3(0.28, 0.4, 0.16), DARK)
	k.kind = MeshKit.M_STEEL
	for j in 4:                                                                # condensers with fans
		var x := -9.0 + 6.0 * j
		k.bevel_box(Vector3(x, 8.6, 1.6), Vector3(3.0, 1.3, 2.0), 0.05, Color("b7bdbf"))
		k.kind = MeshKit.M_PLAIN
		for s: float in [-0.72, 0.72]:
			k.lathe(Vector3(x + s, 9.26, 1.6), PackedVector2Array([Vector2(0.58, 0.0), Vector2(0.58, 0.14), Vector2(0.5, 0.14), Vector2(0.0, 0.05)]), 14, DARK, 1)
		k.kind = MeshKit.M_STEEL
		k.tube(PackedVector3Array([Vector3(x, 8.2, 0.6), Vector3(x, 8.05, -1.0), Vector3(x + 2.0, 8.05, -1.0)]), 0.08, 6, STEEL)
	_board(k, labels, Vector3(0, 5.55, -4.86), 13.6, trim)
	boxes.append([0.0, -0.6, 13.5, 7.0, 9.0])

# The apron between the road and the yard, draped over the ground: `height` gives the ground at a plan point.
static func apron(road_c: Vector2, axis: Vector2, out: Vector2, half_len: float, from_d: float, to_d: float, height: Callable) -> ArrayMesh:
	var k := MeshKit.new()
	k.kind = MeshKit.M_CONCRETE
	var nx := 42
	var nz := 14
	var p := func(i: int, j: int) -> Vector3:
		var q := road_c + axis * lerpf(-half_len, half_len, float(i) / nx) + out * lerpf(from_d, to_d, float(j) / nz)
		return Vector3(q.x, float(height.call(q)) + 0.06, q.y)
	for j in nz:
		for i in nx:
			@warning_ignore("integer_division")
			var tone := 0.90 + 0.05 * float(((i / 3) * 7 + (j / 3) * 3) % 4)      # slabs about three metres long
			var a: Vector3 = p.call(i, j)
			var b: Vector3 = p.call(i + 1, j)
			var c: Vector3 = p.call(i + 1, j + 1)
			var d: Vector3 = p.call(i, j + 1)
			var n := (d - a).cross(b - a).normalized()
			k.quad(a, b, c, d, n if n.y > 0.0 else -n, Color(0.60 * tone, 0.585 * tone, 0.55 * tone))
	return k.to_mesh(SiteModels.material())
