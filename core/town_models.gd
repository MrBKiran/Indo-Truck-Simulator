extends RefCounted
# What makes a street an Indian street: plastered houses and shops with painted boards, people on foot, cattle and parked
# two- and three-wheelers. All original low-polygon shapes. Buildings are baked into the cell's one mesh by
# core/road_mesh.gd (worker thread); people, cattle and parked vehicles are MultiMeshes made by core/road_stream.gd.

const MeshKit = preload("res://core/mesh_kit.gd")
const Look = preload("res://core/look.gd")
const TrafficModels = preload("res://core/traffic_models.gd")

const WALLS := ["e3d7b4", "cfe0d2", "e8c9a8", "d9d6cc", "b9d0dc", "e6b98f", "e9e2c4", "cbb6c8"]
const TRIMS := ["8a4a34", "2f6a63", "9b3a2c", "5a6a72", "2d5277", "7a5a2c", "3f6b45", "6d3f5e"]
const SHUTTERS := ["3f6f8f", "7d8a86", "8a4a34", "4f7a5a"]
const BOARDS := ["b3261e", "14507a", "e0a526", "1f6b3f", "7a2a5c", "d85f1e"]
# Words any shop may use, Kannada first; no real business is named.
const SHOP_NAMES := [["ಕಿರಾಣಿ ಅಂಗಡಿ", "PROVISION STORE"], ["ಮೆಡಿಕಲ್ಸ್", "MEDICALS"], ["ಬೇಕರಿ", "BAKERY"], ["ಹೋಟೆಲ್", "HOTEL  MEALS READY"], ["ಟೈಲರ್ಸ್", "TAILORS"],
	["ಹಾರ್ಡ್‌ವೇರ್", "HARDWARE & PAINTS"], ["ಮೊಬೈಲ್", "MOBILE RECHARGE"], ["ಟೈರ್ ಪಂಚರ್", "TYRE PUNCTURE"], ["ಬಟ್ಟೆ ಅಂಗಡಿ", "TEXTILES"], ["ಟೀ ಸ್ಟಾಲ್", "TEA STALL"]]
const LIFE := ["man", "woman", "cow", "bike", "auto", "car"]
const LIFE_VARIANTS := 3

static var _life := {}

# A house or shop of 1 to 3 floors standing on y = 0, its front towards +z.
static func building(kind: String, hx: float, hz: float, floors: int, tint: int) -> MeshKit:
	var k := MeshKit.new()
	var fh := 3.3
	var h := fh * floors + 0.4                                 # the first 0.4 m are the plinth
	var wall := Color(WALLS[tint % 8])
	var trim := Color(TRIMS[(tint * 3 + floors) % 8])
	var shop := kind == "shop"
	k.kind = MeshKit.M_PLASTER
	k.box(Vector3(0, h * 0.5, 0), Vector3(hx * 2.0, h, hz * 2.0), wall)
	k.kind = MeshKit.M_CONCRETE
	k.box(Vector3(0, 0.22, 0.25), Vector3(hx * 2.0 + 0.3, 0.44, hz * 2.0 + 0.8), Color(0.56, 0.54, 0.50))
	for f in floors:                                           # floor slabs show as bands, the top one carries the parapet
		k.box(Vector3(0, 0.4 + fh * (f + 1), 0.15), Vector3(hx * 2.0 + 0.5, 0.14, hz * 2.0 + 0.8), trim.lerp(Color(0.6, 0.58, 0.54), 0.35))
	k.kind = MeshKit.M_PLASTER
	k.box(Vector3(0, h + 0.38, hz - 0.07), Vector3(hx * 2.0, 0.66, 0.14), trim if tint % 3 == 0 else wall.lightened(0.1))
	for sx: float in [-1.0, 1.0]:
		k.box(Vector3(sx * (hx - 0.07), h + 0.33, 0), Vector3(0.14, 0.56, hz * 2.0), wall)
	var bays := maxi(int(hx * 2.0 / 3.1), 1)
	var bw := hx * 2.0 / bays
	for f in floors:
		var y := 0.4 + fh * f
		for q in bays:
			var x := -hx + bw * (q + 0.5)
			if f == 0 and shop:
				k.kind = MeshKit.M_SHUTTER if (q + tint) % 3 != 0 else MeshKit.M_PLAIN       # every third shop is open: dark inside
				var col := Color(SHUTTERS[(q + tint) % 4]) if (q + tint) % 3 != 0 else Color(0.09, 0.07, 0.06)
				k.quad(Vector3(x - bw * 0.42, y + 0.05, hz + 0.03), Vector3(x + bw * 0.42, y + 0.05, hz + 0.03), Vector3(x + bw * 0.42, y + 2.35, hz + 0.03), Vector3(x - bw * 0.42, y + 2.35, hz + 0.03), Vector3.BACK, col)
				k.kind = MeshKit.M_SIGN
				k.box(Vector3(x, y + 2.82, hz + 0.14), Vector3(bw * 0.92, 0.72, 0.12), Color(BOARDS[(q * 2 + tint) % 6]))
				continue
			var door := f == 0 and q == tint % bays
			var y0 := y + (0.02 if door else 1.0)
			var y1 := y + 2.15
			var half := 0.48 if door else 0.62
			k.kind = MeshKit.M_PAINT if door else MeshKit.M_WINDOW
			k.quad(Vector3(x - half, y0, hz + 0.02), Vector3(x + half, y0, hz + 0.02), Vector3(x + half, y1, hz + 0.02), Vector3(x - half, y1, hz + 0.02), Vector3.BACK, trim if door else Color(0.13, 0.16, 0.17))
			if not door:
				k.kind = MeshKit.M_CONCRETE
				k.box(Vector3(x, y1 + 0.10, hz + 0.18), Vector3(1.6, 0.07, 0.40), trim)
	if shop:                                                   # tin awning over the pavement
		k.kind = MeshKit.M_SHEET
		k.quad(Vector3(-hx, 2.86, hz + 0.2), Vector3(hx, 2.86, hz + 0.2), Vector3(hx, 2.52, hz + 1.7), Vector3(-hx, 2.52, hz + 1.7), Vector3(0, 1, 0.2), Color("8f9a9a") if tint % 2 == 0 else Color("4d7d9c"))
		k.quad(Vector3(-hx, 2.83, hz + 0.2), Vector3(hx, 2.83, hz + 0.2), Vector3(hx, 2.49, hz + 1.7), Vector3(-hx, 2.49, hz + 1.7), Vector3(0, -1, -0.2), Color(0.36, 0.36, 0.36))
	elif floors == 1 and tint % 2 == 1:                        # an older house: tiled roof over the front, verandah posts
		k.kind = MeshKit.M_TILES
		k.quad(Vector3(-hx - 0.3, 3.35, hz), Vector3(hx + 0.3, 3.35, hz), Vector3(hx + 0.3, 2.55, hz + 1.9), Vector3(-hx - 0.3, 2.55, hz + 1.9), Vector3(0, 1, 0.42), Color("a5583a"))
		k.quad(Vector3(-hx - 0.3, 3.31, hz), Vector3(hx + 0.3, 3.31, hz), Vector3(hx + 0.3, 2.51, hz + 1.9), Vector3(-hx - 0.3, 2.51, hz + 1.9), Vector3(0, -1, -0.42), Color(0.30, 0.24, 0.2))
		k.kind = MeshKit.M_PLANKS
		for sx: float in [-1.0, 1.0]:
			k.box(Vector3(sx * hx * 0.9, 1.3, hz + 1.7), Vector3(0.13, 2.5, 0.13), Color("7a5a3c"))
	elif floors > 1:                                           # a balcony rail on the first floor
		k.kind = MeshKit.M_STEEL
		k.box(Vector3(0, 0.4 + fh + 0.95, hz + 0.50), Vector3(hx * 2.0 + 0.3, 0.06, 0.06), trim)
		k.box(Vector3(0, 0.4 + fh + 0.55, hz + 0.50), Vector3(hx * 2.0 + 0.3, 0.05, 0.05), trim)
	for sx: float in [-1.0, 1.0]:                              # one window per floor on the sides
		for f in floors:
			var y := 0.4 + fh * f
			k.kind = MeshKit.M_WINDOW
			k.quad(Vector3(sx * (hx + 0.015), y + 1.05, -0.6), Vector3(sx * (hx + 0.015), y + 1.05, 0.6), Vector3(sx * (hx + 0.015), y + 2.1, 0.6), Vector3(sx * (hx + 0.015), y + 2.1, -0.6), Vector3(sx, 0, 0), Color(0.13, 0.16, 0.17))
	if tint % 3 != 1:                                          # roof tank
		k.kind = MeshKit.M_PLASTIC_TANK
		k.lathe(Vector3(hx * 0.4, h + 0.05, -hz * 0.35), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.55, 0.0), Vector2(0.55, 0.95), Vector2(0.2, 1.15), Vector2(0.0, 1.17)]), 8, Color(0.07, 0.07, 0.08), 1)
	k.shade_below(0.0, 1.5, 0.74)
	return k

# ---------------------------------------------------------------- people, cattle, parked vehicles
# The meshes used by the MultiMeshes: life_mesh("man", 0..2). Built once.
static func life_mesh(kind: String, v: int) -> ArrayMesh:
	var key := "%s|%d" % [kind, v]
	if _life.has(key):
		return _life[key]
	var m: ArrayMesh
	if kind in ["bike", "auto", "car"]:
		m = parked_bike(v) if kind == "bike" else TrafficModels.build(kind, v * 2)["body"]
	else:
		var k := MeshKit.new()
		if kind == "cow":
			_cow(k, v)
		else:
			_standing(k, kind == "woman", v)
		m = k.to_mesh(Look.solid())
	_life[key] = m
	return m

static func warm() -> void:
	for kind: String in LIFE:
		for v in LIFE_VARIANTS:
			life_mesh(kind, v)

static func _ring(at: Vector3, rx: float, rz: float, n := 8) -> Array:
	var out: Array = []
	for j in n:
		var a := TAU * j / n
		out.append(at + Vector3(cos(a) * rx, 0, sin(a) * rz))
	return out

# A person standing, facing -z. Men wear a shirt over trousers or a white panche, women a sari.
static func _standing(k: MeshKit, woman: bool, v: int) -> void:
	var skin := [Color("6e4a34"), Color("7d563c"), Color("5a3b29")][v] as Color
	var top := [Color("9c2a22"), Color("d6d3c8"), Color("2a567e")][v] as Color
	if woman:
		top = [Color("b0305c"), Color("d08a1e"), Color("2c7a5a")][v]
	var low := top.darkened(0.1) if woman else ([Color("2b3038"), Color("e6e2d6"), Color("4a4338")][v] as Color)
	k.kind = MeshKit.M_PLASTER
	k.loft([_ring(Vector3(0, 0.05, 0), 0.17, 0.13), _ring(Vector3(0, 0.5, 0), 0.15, 0.12), _ring(Vector3(0, 0.92, 0), 0.17, 0.12)], low)
	k.loft([_ring(Vector3(0, 0.90, 0), 0.175, 0.125), _ring(Vector3(0, 1.15, 0), 0.165, 0.11), _ring(Vector3(0, 1.38, 0), 0.205, 0.115), _ring(Vector3(0, 1.46, 0), 0.09, 0.07)], top)
	for s: float in [-1.0, 1.0]:
		k.tube(PackedVector3Array([Vector3(s * 0.20, 1.38, 0), Vector3(s * 0.26, 1.12, 0.02)]), 0.045, 5, top)
		k.tube(PackedVector3Array([Vector3(s * 0.26, 1.12, 0.02), Vector3(s * 0.23, 0.86, -0.07)]), 0.035, 5, skin)
	k.lathe(Vector3(0, 1.58, -0.01), PackedVector2Array([Vector2(0.05, -0.14), Vector2(0.095, -0.07), Vector2(0.105, 0.02), Vector2(0.0, 0.10)]), 8, skin, 1)
	k.lathe(Vector3(0, 1.62, 0.015), PackedVector2Array([Vector2(0.112, -0.05), Vector2(0.108, 0.03), Vector2(0.0, 0.10)]), 8, Color("15110f"), 1)
	if woman:                                                  # the end of the sari over one shoulder, and a bun
		k.quad(Vector3(-0.20, 1.44, -0.10), Vector3(-0.05, 1.44, -0.12), Vector3(0.18, 0.95, -0.14), Vector3(0.02, 0.92, -0.14), Vector3(0, 0, -1), top.lightened(0.25))
		k.blob(Vector3(0, 1.58, 0.11), Vector3(0.05, 0.05, 0.05), 6, 4, Color("15110f"))

# A Deccan bullock or cow: hump, dewlap, short horns. Facing -z.
static func _cow(k: MeshKit, v: int) -> void:
	var hide := [Color("d8d2c4"), Color("8a5a3a"), Color("3a332e")][v] as Color
	k.kind = MeshKit.M_PLASTER
	var body: Array = []
	for s: Array in [[0.72, 0.16, 1.05, 0.16], [0.60, 0.27, 1.02, 0.30], [0.20, 0.31, 0.98, 0.34], [-0.30, 0.29, 1.00, 0.33], [-0.55, 0.23, 1.04, 0.29], [-0.78, 0.13, 1.16, 0.18]]:
		var ring: Array = []
		for j in 8:
			var a := TAU * j / 8.0
			ring.append(Vector3(cos(a) * float(s[1]), float(s[2]) + sin(a) * float(s[3]), float(s[0])))
		body.append(ring)
	k.loft(body, hide)
	k.blob(Vector3(0, 1.34, -0.42), Vector3(0.12, 0.16, 0.18), 6, 4, hide)
	k.blob(Vector3(0, 1.30, -1.02), Vector3(0.11, 0.13, 0.27), 7, 5, hide)
	k.blob(Vector3(0, 1.22, -1.24), Vector3(0.075, 0.075, 0.08), 6, 4, hide.darkened(0.35))
	for sx: float in [-1.0, 1.0]:
		for z: float in [-0.48, 0.55]:
			k.tube(PackedVector3Array([Vector3(sx * 0.17, 0.85, z), Vector3(sx * 0.16, 0.42, z + 0.02), Vector3(sx * 0.16, 0.0, z)]), 0.055, 5, hide.darkened(0.12))
		k.tube(PackedVector3Array([Vector3(sx * 0.07, 1.42, -0.94), Vector3(sx * 0.17, 1.55, -0.95), Vector3(sx * 0.15, 1.68, -0.99)]), 0.022, 4, Color("3b352e"))
		k.blob(Vector3(sx * 0.17, 1.36, -0.88), Vector3(0.09, 0.035, 0.045), 5, 3, hide.darkened(0.1))
	k.tube(PackedVector3Array([Vector3(0, 1.2, 0.72), Vector3(0, 0.9, 0.84), Vector3(0, 0.55, 0.82)]), 0.018, 4, hide.darkened(0.3))

# A motorcycle on its side stand: the traffic's motorcycle without its rider. Facing -z.
static func parked_bike(v: int) -> ArrayMesh:
	var k := MeshKit.new()
	TrafficModels._bike(k, MeshKit.new(), Color.WHITE, [Color("8c1d1a"), Color("26282b"), Color("1f3a5c")][v] as Color, false)
	return k.to_mesh(Look.solid())

# Who stands and what is parked in front of the shops and houses of a cell: {"man|0": rows of 12 floats, ...}, MultiMesh
# transform rows. Worker thread. dist: how far each point of the cell is from a road's edge (Plants.road_distance).
static func street_life(map, key: Vector2i, dist: PackedFloat32Array, raster: float, sites) -> Dictionary:
	var out := {}
	var m := int(map.cell_m / raster) + 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([key, 77])
	var ids: PackedInt32Array = map.cell_slot(key, "buildings")
	for bi in ids:
		var b: Dictionary = map.buildings[bi]
		var kind := String(b["kind"])
		if kind not in ["shop", "house", "eatery"]:
			continue
		var a := float(b["yaw_en"])
		var front := Vector2(sin(a), cos(a))
		var along := Vector2(cos(a), -sin(a))
		var c := Vector2(float(b["centre"][0]), float(b["centre"][1]))
		var hx := float(b["half"][0])
		var hz := float(b["half"][1])
		var want: Array = []
		if kind == "house":
			if rng.randf() < 0.22:
				want.append(["cow", 2.6])
			if rng.randf() < 0.30:
				want.append([["man", "woman"][rng.randi() % 2], 1.4])
			if rng.randf() < 0.25:
				want.append(["bike", 1.7])
		else:
			for n in rng.randi() % 4:
				want.append([["man", "man", "woman"][rng.randi() % 3], 0.9])
			if rng.randf() < 0.55:
				want.append(["bike", 1.6])
			if rng.randf() < 0.30:
				want.append(["bike", 1.6])
			if rng.randf() < 0.16:
				want.append(["auto", 1.9])
			elif rng.randf() < 0.08:
				want.append(["car", 1.9])
		for w: Array in want:
			var p := c + front * (hz + float(w[1]) + rng.randf() * 0.5) + along * rng.randf_range(-hx, hx)
			var i := int((p.x - key.x * map.cell_m) / raster)
			var j := int((p.y - key.y * map.cell_m) / raster)
			var need := {"car": 1.6, "auto": 1.4, "cow": 1.2}.get(w[0], 0.7) as float
			if i < 0 or j < 0 or i >= m or j >= m or dist[j * m + i] < need or (sites != null and sites.keeps_out(p.x, p.y)):
				continue
			var yaw := a + (rng.randf_range(-0.25, 0.25) + (PI * 0.5 if w[0] in ["car", "auto"] else 0.0) if w[0] in ["bike", "car", "auto"] else rng.randf() * TAU)
			var id := "%s|%d" % [w[0], rng.randi() % LIFE_VARIANTS]
			var rows: PackedFloat32Array = out.get(id, PackedFloat32Array())
			var cs := cos(yaw)
			var sn := sin(yaw)
			rows.append_array(PackedFloat32Array([cs, 0.0, sn, p.x, 0.0, 1.0, 0.0, map.terrain_h(p.x, p.y) + 0.01, -sn, 0.0, cs, p.y]))
			out[id] = rows
	return out
