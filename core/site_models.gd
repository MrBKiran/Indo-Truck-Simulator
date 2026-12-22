extends RefCounted
# The sites on the NH 48 pilot: a depot warehouse, the fuel station and the toll plaza canopy. All original shapes, built with
# MeshKit in one mesh each and drawn with the shared photo-textured material (core/look.gd); every name on them is fictional.
# Each function returns {"mesh": ArrayMesh, "labels": [{text, pos, size, col, flat}]}; core/road_sites.gd turns the labels
# into Label3D nodes (the lettering of signs), places the model and registers the collision boxes.
#
# Model frame (the same for all three): the origin is on the ground, -z is the way the front of the building faces (towards
# the road for a depot and the fuel station, the direction of travel for the toll canopy), +x is to the right of that.
# Collision boxes live in core/road_sites.gd: keep walls, columns and pump islands where they are.

const MeshKit = preload("res://core/mesh_kit.gd")
const Look = preload("res://core/look.gd")

const CONCRETE := Color("b9b5aa")
const STEEL := Color("7d8386")
const DARK := Color("26282a")
const WHITE := Color("d9d9d4")
const YELLOW := Color("d99f1c")
const RED := Color("a3271f")
const GLASS := Color("2a3a42")

static func material() -> Material:
	return Look.solid()

static func _bands(k: MeshKit, p: Vector3, r: float, h: float, n: int) -> void:
	k.kind = MeshKit.M_PAINT
	for j in n:
		k.cylinder(p + Vector3(0, h * (j + 0.5) / n, 0), r, h / n, 14, YELLOW if j % 2 == 0 else DARK, 1, j == n - 1)

# A sack: a soft pillow of cloth.
static func _sack(k: MeshKit, p: Vector3, turn: int) -> void:
	k.kind = MeshKit.M_PLASTER
	k.blob(p, Vector3(0.46, 0.17, 0.30), 9, 5, Color("a8946a").darkened(0.05 * (turn % 3)), turn, 0.07)

# A depot warehouse 20 m wide and 12 m deep; its loading front (shutters, dock, canopy) faces -z.
static func warehouse(name_col: Color, wall: Color) -> Dictionary:
	var k := MeshKit.new()
	var labels: Array = []
	k.kind = MeshKit.M_CONCRETE
	k.box(Vector3(0, -0.2, 0), Vector3(21.0, 1.0, 13.0), CONCRETE.darkened(0.15))                                          # plinth, top at y = 0.3
	k.kind = MeshKit.M_PLASTER
	k.box(Vector3(0, 3.55, 0), Vector3(20.0, 6.5, 12.0), wall)
	k.box(Vector3(0, 0.9, 0), Vector3(20.06, 1.2, 12.06), name_col.lerp(Color("6a625a"), 0.45))                             # painted lower band
	for x: float in [-10.0, -5.0, 0.0, 5.0, 10.0]:                                                                          # the frame shows in the walls
		k.box(Vector3(x * 0.995, 3.55, 0), Vector3(0.34, 6.5, 12.24), wall.darkened(0.10))
	k.kind = MeshKit.M_SHEET
	for s: float in [-1.0, 1.0]:                                                                                           # gable roof, ridge along x
		k.quad(Vector3(-10.6, 6.75, s * 6.7), Vector3(10.6, 6.75, s * 6.7), Vector3(10.6, 8.35, 0.0), Vector3(-10.6, 8.35, 0.0), Vector3(0, 1.0, s * 0.24), Color("8fa3ab"))
		k.quad(Vector3(-10.6, 6.70, s * 6.7), Vector3(10.6, 6.70, s * 6.7), Vector3(10.6, 8.30, 0.0), Vector3(-10.6, 8.30, 0.0), Vector3(0, -1.0, -s * 0.24), Color("5a666b"))
		for x: float in [-6.0, 0.0, 6.0]:                                                                                   # sky-lights
			k.kind = MeshKit.M_PLAIN
			k.quad(Vector3(x - 0.5, 7.04, s * 5.6), Vector3(x + 0.5, 7.04, s * 5.6), Vector3(x + 0.5, 8.06, s * 1.35), Vector3(x - 0.5, 8.06, s * 1.35), Vector3(0, 1.0, s * 0.24), Color("cfd8d6"))
			k.kind = MeshKit.M_SHEET
	k.kind = MeshKit.M_PLASTER
	k.prism_zy(PackedVector2Array([Vector2(-6.0, 6.7), Vector2(0.0, 8.22), Vector2(6.0, 6.7)]), -10.0, 10.0, wall)
	k.kind = MeshKit.M_STEEL
	for x: float in [-7.5, -2.5, 2.5, 7.5]:                                                                                 # turbine ventilators
		k.lathe(Vector3(x, 8.55, 0), PackedVector2Array([Vector2(0.18, -0.25), Vector2(0.18, 0.0), Vector2(0.34, 0.10), Vector2(0.36, 0.30), Vector2(0.20, 0.46), Vector2(0.0, 0.50)]), 14, Color("b4b9bb"), 1)
	for s: float in [-1.0, 1.0]:
		k.tube(PackedVector3Array([Vector3(-10.6, 6.68, s * 6.78), Vector3(10.6, 6.68, s * 6.78)]), 0.09, 6, STEEL)          # gutters and downpipes
		k.tube(PackedVector3Array([Vector3(s * 9.7, 6.6, -6.2), Vector3(s * 9.7, 0.4, -6.2)]), 0.06, 6, STEEL)
	for i in 5:                                                                                                            # roller shutters on the front
		var x := -8.0 + 4.0 * float(i)
		var open := i == 2
		k.kind = MeshKit.M_SHUTTER
		if open:
			k.kind = MeshKit.M_PLAIN
			k.box(Vector3(x, 2.3, -6.05), Vector3(3.3, 3.9, 0.1), Color("0c0d0e"))
			k.kind = MeshKit.M_SHUTTER
			k.box(Vector3(x, 4.0, -6.09), Vector3(3.3, 0.6, 0.06), Color("8f999e"))
		else:
			k.box(Vector3(x, 2.3, -6.06), Vector3(3.3, 3.9, 0.1), [Color("8f999e"), Color("5d7f86")][i % 2])
		k.kind = MeshKit.M_CONCRETE
		for s: float in [-1.0, 1.0]:
			k.box(Vector3(x + s * 1.74, 2.3, -6.10), Vector3(0.18, 4.0, 0.22), CONCRETE)
		k.box(Vector3(x, 4.36, -6.10), Vector3(3.66, 0.22, 0.22), CONCRETE)
	k.kind = MeshKit.M_CONCRETE
	k.box(Vector3(0, 0.62, -7.1), Vector3(20.0, 0.64, 2.2), CONCRETE)                                                       # loading dock
	k.kind = MeshKit.M_PAINT
	for i in 40:                                                                                                           # its warning edge
		k.box(Vector3(-9.75 + 0.5 * i, 0.86, -8.205), Vector3(0.5, 0.16, 0.02), YELLOW if i % 2 == 0 else DARK)
	k.kind = MeshKit.M_RUBBER
	for i in 7:
		k.bevel_box(Vector3(-9.0 + 3.0 * float(i), 0.62, -8.26), Vector3(0.36, 0.42, 0.14), 0.04, DARK)                     # dock bumpers
	k.kind = MeshKit.M_SHEET
	k.quad(Vector3(-9.8, 5.45, -6.0), Vector3(9.8, 5.45, -6.0), Vector3(9.8, 5.02, -9.9), Vector3(-9.8, 5.02, -9.9), Vector3(0, 1, -0.11), Color("8fa3ab"))
	k.quad(Vector3(-9.8, 5.41, -6.0), Vector3(9.8, 5.41, -6.0), Vector3(9.8, 4.98, -9.9), Vector3(-9.8, 4.98, -9.9), Vector3(0, -1, 0.11), Color("5a666b"))
	k.kind = MeshKit.M_STEEL
	k.bevel_box(Vector3(0, 4.98, -9.9), Vector3(19.7, 0.24, 0.10), 0.03, name_col)
	for x: float in [-9.0, -3.0, 3.0, 9.0]:
		k.tube(PackedVector3Array([Vector3(x, 0.3, -9.6), Vector3(x, 5.0, -9.6)]), 0.085, 10, STEEL)
		k.tube(PackedVector3Array([Vector3(x, 4.95, -9.6), Vector3(x, 5.30, -6.1)]), 0.05, 6, STEEL)
		_bands(k, Vector3(x, 0.3, -9.6), 0.12, 1.0, 4)
	k.kind = MeshKit.M_SIGN
	k.bevel_box(Vector3(0, 6.15, -6.16), Vector3(13.6, 1.05, 0.16), 0.03, name_col)                                         # name board
	labels.append({"text": "", "pos": Vector3(0, 6.15, -6.27), "size": 1.0, "col": Color("fff7df"), "flat": false, "tag": "name"})
	k.kind = MeshKit.M_PLASTER
	k.box(Vector3(12.0, 1.9, -1.0), Vector3(3.6, 3.2, 5.0), Color("cbbfa2"))                                                # site office
	k.kind = MeshKit.M_CONCRETE
	k.box(Vector3(12.0, 3.58, -1.0), Vector3(4.3, 0.18, 5.7), CONCRETE)
	k.kind = MeshKit.M_WINDOW
	k.quad(Vector3(11.0, 1.5, -3.52), Vector3(12.0, 1.5, -3.52), Vector3(12.0, 2.6, -3.52), Vector3(11.0, 2.6, -3.52), Vector3.FORWARD, GLASS)
	k.kind = MeshKit.M_PAINT
	k.box(Vector3(12.95, 1.35, -3.52), Vector3(0.95, 2.1, 0.06), Color("2f5a63"))
	k.kind = MeshKit.M_RUBBER
	k.lathe(Vector3(12.6, 3.67, 0.2), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.62, 0.0), Vector2(0.62, 0.95), Vector2(0.50, 1.10), Vector2(0.22, 1.16), Vector2(0.22, 1.24), Vector2(0.0, 1.24)]), 16, Color("1d1e1f"), 1)   # roof water tank
	for i in 9:                                                                                                            # sacks on the dock
		@warning_ignore("integer_division")
		_sack(k, Vector3(-8.9 + 0.86 * (i % 4) + (0.4 if i > 6 else 0.0), 1.10 + 0.30 * int(i / 4), -6.62), i)
	k.kind = MeshKit.M_PLANKS
	for i in 4:                                                                                                            # pallets and crates
		k.box(Vector3(6.4, 1.02 + 0.13 * i, -6.75), Vector3(1.1, 0.10, 0.95), Color("a58763"))
	k.box(Vector3(8.4, 1.45, -6.75), Vector3(1.0, 1.0, 0.9), Color("a58763"))
	k.kind = MeshKit.M_PAINT
	for i in 3:                                                                                                            # drums by the office
		k.lathe(Vector3(9.3 + 0.62 * i, 0.55, -4.9), PackedVector2Array([Vector2(0.0, -0.44), Vector2(0.28, -0.44), Vector2(0.28, -0.16), Vector2(0.295, -0.14), Vector2(0.28, -0.12), Vector2(0.28, 0.14), Vector2(0.295, 0.16), Vector2(0.28, 0.18), Vector2(0.28, 0.44), Vector2(0.0, 0.43)]), 14, [Color("2a567e"), Color("8c3a1e"), Color("2a567e")][i], 1)
	k.kind = MeshKit.M_STEEL
	k.tube(PackedVector3Array([Vector3(-11.4, -0.4, -9.4), Vector3(-11.4, 6.2, -9.4), Vector3(-11.4, 6.6, -8.6)]), 0.06, 8, STEEL)   # yard lamp
	k.kind = MeshKit.M_LAMP
	k.bevel_box(Vector3(-11.4, 6.58, -8.4), Vector3(0.28, 0.08, 0.55), 0.03, Color("f4e7c0"))
	k.shade_below(-0.3, 2.2, 0.72)
	return {"mesh": k.to_mesh(material()), "labels": labels}

# A small fuel station: pump islands next to the bay (at z = -7.6), a canopy over them, a shop behind. Road at z = -11.
static func fuel_station(price_text: String) -> Dictionary:
	var k := MeshKit.new()
	var labels: Array = []
	var brand := Color("1d6a66")
	k.kind = MeshKit.M_CONCRETE
	k.box(Vector3(0, -0.3, -2.0), Vector3(19.0, 0.8, 13.0), CONCRETE)                                                       # forecourt slab, top at y = 0.1
	for x: float in [-3.2, 3.2]:                                                                                            # pump islands
		k.kind = MeshKit.M_CONCRETE
		k.bevel_box(Vector3(x, 0.22, -7.6), Vector3(3.0, 0.32, 1.0), 0.06, CONCRETE.lightened(0.1))
		k.kind = MeshKit.M_PAINT
		for s: float in [-1.0, 1.0]:
			for j in 10:
				k.box(Vector3(x - 1.35 + 0.3 * j, 0.24, -7.6 + s * 0.505), Vector3(0.3, 0.2, 0.01), YELLOW if j % 2 == 0 else DARK)
			k.tube(PackedVector3Array([Vector3(x + s * 1.38, 0.38, -7.95), Vector3(x + s * 1.38, 1.15, -7.95), Vector3(x + s * 1.38, 1.15, -7.25), Vector3(x + s * 1.38, 0.38, -7.25)]), 0.04, 8, YELLOW)
		for px: float in [-0.7, 0.7]:
			k.kind = MeshKit.M_PAINT
			k.bevel_box(Vector3(x + px, 1.22, -7.6), Vector3(0.66, 1.70, 0.46), 0.05, WHITE)                                  # a dispenser
			k.bevel_box(Vector3(x + px, 2.14, -7.6), Vector3(0.74, 0.26, 0.50), 0.05, brand)
			k.bevel_box(Vector3(x + px, 0.62, -7.6), Vector3(0.68, 0.40, 0.48), 0.04, brand)
			for s: float in [-1.0, 1.0]:
				k.kind = MeshKit.M_GLASS
				k.quad(Vector3(x + px - 0.24, 1.55, -7.6 + s * 0.236), Vector3(x + px + 0.24, 1.55, -7.6 + s * 0.236), Vector3(x + px + 0.24, 1.90, -7.6 + s * 0.236), Vector3(x + px - 0.24, 1.90, -7.6 + s * 0.236), Vector3(0, 0, s), Color("16201c"))
				k.kind = MeshKit.M_LAMP
				for j in 2:
					k.box(Vector3(x + px, 1.66 + 0.14 * j, -7.6 + s * 0.238), Vector3(0.30, 0.055, 0.004), Color("b8d8a8"))
				k.kind = MeshKit.M_RUBBER
				k.tube(PackedVector3Array([Vector3(x + px + 0.36, 1.95, -7.6 + s * 0.12), Vector3(x + px + 0.44, 1.2, -7.6 + s * 0.20), Vector3(x + px + 0.42, 0.62, -7.6 + s * 0.22), Vector3(x + px + 0.37, 0.9, -7.6 + s * 0.16), Vector3(x + px + 0.36, 1.35, -7.6 + s * 0.12)]), 0.02, 6, DARK)
	k.kind = MeshKit.M_SHEET
	k.box(Vector3(0, 5.12, -4.5), Vector3(16.8, 0.16, 8.5), WHITE)                                                           # canopy: ceiling, fascia, roof
	k.kind = MeshKit.M_PAINT
	for z: float in [-8.8, -0.2]:
		k.bevel_box(Vector3(0, 5.42, z), Vector3(17.1, 0.95, 0.16), 0.05, brand)
		k.box(Vector3(0, 5.12, z), Vector3(17.12, 0.12, 0.18), YELLOW)
	for x: float in [-8.5, 8.5]:
		k.bevel_box(Vector3(x, 5.42, -4.5), Vector3(0.16, 0.95, 8.7), 0.05, brand)
		k.box(Vector3(x, 5.12, -4.5), Vector3(0.18, 0.12, 8.72), YELLOW)
	k.kind = MeshKit.M_LAMP
	for x: float in [-6.0, -2.0, 2.0, 6.0]:
		for z: float in [-7.0, -4.4]:
			k.bevel_box(Vector3(x, 5.02, z), Vector3(0.6, 0.05, 0.6), 0.02, Color("f6f2dc"))
	for x: float in [-6.0, 0.0, 6.0]:
		k.kind = MeshKit.M_SHEET
		k.cylinder(Vector3(x, 2.6, -2.0), 0.26, 5.0, 18, WHITE, 1, false)                                                   # canopy columns
		_bands(k, Vector3(x, 0.1, -2.0), 0.30, 1.0, 4)
	k.kind = MeshKit.M_PLASTER
	k.box(Vector3(0, 2.0, 4.0), Vector3(9.0, 3.8, 5.0), Color("d5ccb4"))                                                    # shop
	k.kind = MeshKit.M_CONCRETE
	k.box(Vector3(0, 3.98, 4.0), Vector3(9.9, 0.22, 5.9), CONCRETE)
	k.kind = MeshKit.M_WINDOW
	for x: float in [-3.1, -1.0, 3.1]:
		k.quad(Vector3(x - 0.95, 0.75, 1.47), Vector3(x + 0.95, 0.75, 1.47), Vector3(x + 0.95, 2.65, 1.47), Vector3(x - 0.95, 2.65, 1.47), Vector3.FORWARD, GLASS)
	k.kind = MeshKit.M_STEEL
	for x: float in [-4.1, -2.05, 0.0, 2.05, 4.1]:
		k.box(Vector3(x, 1.65, 1.45), Vector3(0.10, 2.1, 0.08), WHITE)
	k.box(Vector3(1.05, 1.25, 1.46), Vector3(1.0, 2.3, 0.05), Color("33444a"))
	k.kind = MeshKit.M_SIGN
	k.bevel_box(Vector3(0, 3.25, 1.38), Vector3(8.6, 0.62, 0.14), 0.03, brand)
	k.kind = MeshKit.M_STEEL
	for x: float in [10.3, 11.7]:                                                                                           # roadside price pylon
		k.tube(PackedVector3Array([Vector3(x, -0.4, -2.0), Vector3(x, 6.9, -2.0)]), 0.08, 8, STEEL)
	k.kind = MeshKit.M_SIGN
	k.bevel_box(Vector3(11.0, 5.7, -2.0), Vector3(2.2, 2.2, 0.26), 0.06, brand)
	k.kind = MeshKit.M_RUBBER
	for x: float in [2.4, 3.7]:
		k.lathe(Vector3(x, 4.09, 4.6), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.56, 0.0), Vector2(0.56, 0.9), Vector2(0.46, 1.04), Vector2(0.2, 1.1), Vector2(0.2, 1.18), Vector2(0.0, 1.18)]), 16, Color("1d1e1f"), 1)
	k.kind = MeshKit.M_STEEL                                                                                                # free-air tower and a bin
	k.bevel_box(Vector3(7.8, 0.9, -5.6), Vector3(0.45, 1.6, 0.35), 0.05, Color("a3271f"))
	k.lathe(Vector3(-7.9, 0.1, -5.4), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.22, 0.0), Vector2(0.27, 0.8), Vector2(0.24, 0.8), Vector2(0.0, 0.7)]), 12, Color("2b6a45"), 1)
	labels.append({"text": "FUEL STATION", "pos": Vector3(0, 5.42, -8.90), "size": 0.8, "col": Color("ffffff"), "flat": false, "tag": ""})
	labels.append({"text": "DIESEL\n" + price_text, "pos": Vector3(11.0, 5.7, -2.15), "size": 0.5, "col": Color("fff1b0"), "flat": false, "tag": "price"})
	labels.append({"text": "SHOP", "pos": Vector3(0, 3.25, 1.29), "size": 0.45, "col": Color("ffffff"), "flat": false, "tag": ""})
	k.shade_below(-0.1, 1.6, 0.75)
	return {"mesh": k.to_mesh(material()), "labels": labels}

# The toll plaza over one carriageway: a curved steel canopy on two columns outside the lanes (x_left, x_right), with a lit
# sign, a lane light and a tag reader over each lane at lane_x[]. Faces -z (travel direction).
static func toll_gantry(x_left: float, x_right: float, lane_x: Array, fee_text: String, plaza: String) -> Dictionary:
	var k := MeshKit.new()
	var labels: Array = []
	var cx := (x_left + x_right) * 0.5
	toll_canopy(k, x_left, x_right, lane_x)
	labels.append({"text": "TOLL PLAZA %s    %s" % [plaza, fee_text], "pos": Vector3(cx, 7.34, CANOPY_D + 0.17), "size": 0.62, "col": Color("fffbe6"), "flat": false, "tag": "back"})
	labels.append({"text": "TOLL PLAZA %s" % plaza, "pos": Vector3(cx, 7.34, -CANOPY_D - 0.17), "size": 0.62, "col": Color("fffbe6"), "flat": false, "tag": ""})
	return {"mesh": k.to_mesh(material()), "labels": labels}

const CANOPY_D := 4.4                       # half the depth of the toll canopy

static func toll_canopy(k: MeshKit, x_left: float, x_right: float, lane_x: Array) -> void:
	var cx := (x_left + x_right) * 0.5
	var span := x_right - x_left + 2.6
	var depth := CANOPY_D
	var blue := Color("1f4a86")
	var board := Color("0f5a3c")
	k.kind = MeshKit.M_SHEET                                                                                                # the arched roof sheet, ribs running across the road
	var over: Array = []
	var under: Array = []
	for j in 13:
		var t := j / 12.0
		var z := lerpf(-depth, depth, t)
		var y := 7.35 + 0.85 * sin(PI * t)
		over.append([Vector3(cx - span * 0.5, y, z), Vector3(cx + span * 0.5, y, z)])
		under.append([Vector3(cx - span * 0.5, y - 0.05, z), Vector3(cx + span * 0.5, y - 0.05, z)])
	for j in 12:
		var n0 := Vector3(0, 1, lerpf(-0.45, 0.45, j / 11.0))
		k.quad(over[j][0], over[j][1], over[j + 1][1], over[j + 1][0], n0, Color("b9c4c8"))
		k.quad(under[j][0], under[j][1], under[j + 1][1], under[j + 1][0], -n0, Color("8b979c"))
	k.kind = MeshKit.M_STEEL
	for x: float in [x_left, x_right]:                                                                                      # columns with branching arms
		k.cylinder(Vector3(x, 3.1, 0.0), 0.24, 6.2, 18, WHITE, 1, false)
		for z: float in [-3.3, -1.2, 1.2, 3.3]:
			k.tube(PackedVector3Array([Vector3(x, 5.0, 0.0), Vector3(x, 7.05 + 0.55 * (1.0 - absf(z) / depth), z)]), 0.085, 8, WHITE)
		k.tube(PackedVector3Array([Vector3(x, 7.05, -depth), Vector3(x, 7.05, depth)]), 0.07, 8, WHITE)
		k.kind = MeshKit.M_CONCRETE
		k.cylinder(Vector3(x, 0.45, 0.0), 0.40, 1.0, 16, CONCRETE, 1, true)
		_bands(k, Vector3(x, 0.95, 0.0), 0.30, 1.1, 4)
		k.kind = MeshKit.M_STEEL
	for z: float in [-3.6, 0.0, 3.6]:                                                                                       # lattice beams across the lanes
		var yb := 6.62 if z == 0.0 else 6.72
		k.tube(PackedVector3Array([Vector3(x_left - 0.9, yb, z), Vector3(x_right + 0.9, yb, z)]), 0.055, 6, WHITE)
		k.tube(PackedVector3Array([Vector3(x_left - 0.9, yb + 0.6, z), Vector3(x_right + 0.9, yb + 0.6, z)]), 0.055, 6, WHITE)
		var n := 14
		for j in n:
			var a := lerpf(x_left - 0.9, x_right + 0.9, float(j) / n)
			var b := lerpf(x_left - 0.9, x_right + 0.9, float(j + 1) / n)
			k.tube(PackedVector3Array([Vector3(a, yb + (0.0 if j % 2 == 0 else 0.6), z), Vector3(b, yb + (0.6 if j % 2 == 0 else 0.0), z)]), 0.03, 5, WHITE)
	for s: float in [-1.0, 1.0]:                                                                                            # fascia boards front and back
		k.kind = MeshKit.M_PAINT
		k.bevel_box(Vector3(cx, 7.32, s * (depth + 0.05)), Vector3(span + 0.1, 1.05, 0.16), 0.05, blue)
		k.box(Vector3(cx, 6.84, s * (depth + 0.06)), Vector3(span + 0.12, 0.10, 0.18), Color("d9871c"))
	k.kind = MeshKit.M_SIGN
	k.bevel_box(Vector3(cx, 7.34, depth + 0.13), Vector3(span * 0.62, 0.86, 0.05), 0.02, board)
	k.bevel_box(Vector3(cx, 7.34, -depth - 0.13), Vector3(span * 0.62, 0.86, 0.05), 0.02, board)
	for x_: Variant in lane_x:
		var lx := float(x_)
		k.kind = MeshKit.M_RUBBER
		k.bevel_box(Vector3(lx, 6.12, 3.62), Vector3(1.15, 0.62, 0.20), 0.05, Color("141618"))                               # lane light and its hood, seen on approach
		k.kind = MeshKit.M_LAMP
		k.cylinder(Vector3(lx - 0.30, 6.12, 3.73), 0.19, 0.02, 16, Color("38d272"), 2, true)
		for j in 3:
			k.box(Vector3(lx + 0.22, 6.27 - 0.15 * j, 3.725), Vector3(0.46, 0.06, 0.01), Color("e8a23a"))
		k.kind = MeshKit.M_STEEL
		k.tube(PackedVector3Array([Vector3(lx, 6.72, 3.6), Vector3(lx, 6.40, 3.6)]), 0.04, 6, STEEL)
		k.tube(PackedVector3Array([Vector3(lx, 6.62, 0.0), Vector3(lx, 6.10, 0.0)]), 0.04, 6, STEEL)
		k.kind = MeshKit.M_PAINT
		k.bevel_box(Vector3(lx, 5.98, 0.0), Vector3(0.62, 0.16, 0.46), 0.05, WHITE)                                          # tag reader and camera
		k.bevel_box(Vector3(lx + 0.55, 6.40, 0.35), Vector3(0.14, 0.14, 0.34), 0.03, WHITE)
		k.kind = MeshKit.M_LAMP
		for z: float in [-2.2, 1.7]:
			k.bevel_box(Vector3(lx, 7.18, z), Vector3(1.2, 0.07, 0.22), 0.02, Color("f6f2dc"))

# Painted outline of a bay, drawn flat. `pts` are the four corners as Vector3 (x, y just above the road, z) in order.
static func bay_outline(pts: Array, col: Color) -> ArrayMesh:
	var k := MeshKit.new()
	k.kind = MeshKit.M_SIGN
	for i in 4:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[(i + 1) % 4]
		var d := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		var n := Vector3(-d.z, 0.0, d.x) * 0.11
		k.quad(a - n, b - n, b + n, a + n, Vector3.UP, col)
	return k.to_mesh(material())
