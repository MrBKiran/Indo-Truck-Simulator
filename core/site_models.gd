extends RefCounted
# Models for the Phase 3 sites on the NH 48 pilot: a depot warehouse, the fuel station and the toll gantry. All of them
# are original low-polygon shapes made with MeshKit (one lit mesh, vertex colours), and every name on them is fictional.
# Each function returns {"mesh": ArrayMesh, "labels": [{text, pos, size, col, flat}]}; core/road_sites.gd turns the
# labels into Label3D nodes (the lettering of signs), places the model and registers the collision boxes.
#
# Model frame (the same for all three): the origin is on the ground, -z is the way the front of the building faces (towards
# the road for a depot and the fuel station, the direction of travel for the gantry), +x is to the right of that.

const MeshKit = preload("res://core/mesh_kit.gd")

const CONCRETE := Color("a9aca6")
const CONCRETE_DARK := Color("8c908b")
const STEEL := Color("5d666d")
const SLATE := Color("2c333a")
const YELLOW := Color("f0b323")
const BLACK := Color("23282d")
const GLASS := Color("25414f")

static func material() -> StandardMaterial3D:
	return MeshKit.material(0.85)

# A depot warehouse 20 m wide and 12 m deep; its loading front (shutters, dock, canopy) faces -z.
static func warehouse(name_col: Color, wall: Color) -> Dictionary:
	var k := MeshKit.new()
	var labels: Array = []
	k.box(Vector3(0, -0.2, 0), Vector3(21.0, 1.0, 13.0), CONCRETE_DARK)                               # plinth, top at y = 0.3
	k.box(Vector3(0, 3.55, 0), Vector3(20.0, 6.5, 12.0), wall)                                        # walls
	k.box(Vector3(0, 0.9, 0), Vector3(20.2, 1.2, 12.2), CONCRETE)                                     # painted lower band
	for s in [-1.0, 1.0]:                                                                             # gable roof, ridge along x
		var sz: float = s
		k.quad(Vector3(-10.4, 6.8, sz * 6.4), Vector3(10.4, 6.8, sz * 6.4), Vector3(10.4, 8.3, 0.0), Vector3(-10.4, 8.3, 0.0), Vector3(0, 1.0, sz * 0.9), Color("56707e") if sz < 0.0 else Color("4d6672"))
	k.prism_zy(PackedVector2Array([Vector2(-6.4, 6.78), Vector2(0.0, 8.28), Vector2(6.4, 6.78)]), -10.38, 10.38, Color("56707e"))
	k.box(Vector3(0, 8.34, 0), Vector3(20.8, 0.12, 0.35), STEEL)                                      # ridge cap
	for s in [-1.0, 1.0]:
		var sz: float = s
		k.box(Vector3(0, 6.75, sz * 6.45), Vector3(20.8, 0.16, 0.2), STEEL)                           # gutters
	for i in 8:                                                                                       # roof ribs, for corrugation
		var x := -9.0 + 2.6 * float(i)
		k.box(Vector3(x, 7.55, -3.3), Vector3(0.1, 0.07, 6.6), Color("3f5460"))
		k.box(Vector3(x, 7.55, 3.3), Vector3(0.1, 0.07, 6.6), Color("3f5460"))
	for i in 5:                                                                                       # roller shutters on the front
		var x := -8.0 + 4.0 * float(i)
		var open := i == 2
		k.box(Vector3(x, 2.3, -6.04), Vector3(3.3, 3.9, 0.1), Color("141a1f") if open else Color("78828a"))
		if not open:
			for j in 8:
				k.box(Vector3(x, 0.6 + 0.46 * float(j), -6.11), Vector3(3.2, 0.05, 0.05), Color("5f696f"))
		k.box(Vector3(x - 1.7, 2.3, -6.08), Vector3(0.14, 3.9, 0.16), STEEL)
		k.box(Vector3(x + 1.7, 2.3, -6.08), Vector3(0.14, 3.9, 0.16), STEEL)
		k.box(Vector3(x, 4.3, -6.08), Vector3(3.6, 0.16, 0.16), STEEL)
	k.box(Vector3(0, 0.62, -7.1), Vector3(20.0, 0.64, 2.2), CONCRETE)                                 # loading dock
	for i in 7:
		k.box(Vector3(-9.0 + 3.0 * float(i), 1.0, -8.22), Vector3(0.4, 0.5, 0.05), Color("1b1d20"))   # dock bumpers
	k.box(Vector3(0, 5.2, -8.0), Vector3(19.0, 0.2, 3.4), Color("3b4a52"))                            # canopy over the dock
	for x in [-9.0, -3.0, 3.0, 9.0]:
		k.box(Vector3(x, 2.75, -9.6), Vector3(0.22, 4.9, 0.22), STEEL)
	k.box(Vector3(0, 5.95, -6.1), Vector3(14.0, 1.35, 0.22), Color("e9e2cf"))                          # name board
	k.box(Vector3(0, 5.95, -6.22), Vector3(13.6, 1.1, 0.06), name_col)
	labels.append({"text": "", "pos": Vector3(0, 5.95, -6.28), "size": 1.0, "col": Color("fff7df"), "flat": false, "tag": "name"})
	for x in [-9.3, 9.3]:                                                                             # side windows
		k.box(Vector3(x, 4.6, -6.03), Vector3(1.6, 1.0, 0.06), GLASS)
	k.box(Vector3(12.0, 1.9, -1.0), Vector3(3.6, 3.2, 5.0), Color("d9d2c0"))                           # site office annex
	k.box(Vector3(12.0, 3.58, -1.0), Vector3(3.9, 0.2, 5.3), SLATE)
	k.box(Vector3(10.17, 2.0, -3.2), Vector3(0.05, 1.0, 1.4), GLASS)
	k.box(Vector3(12.0, 1.3, -3.53), Vector3(1.0, 2.0, 0.08), Color("6a5a48"))
	for i in 3:                                                                                       # stacked sacks and crates beside the dock
		for j in 2:
			k.box(Vector3(-12.2 + 1.1 * float(i), 0.55 + 0.5 * float(j), -4.2), Vector3(1.0, 0.45, 0.8), Color("d9c9a0") if (i + j) % 2 == 0 else Color("cdbb8e"))
	for i in 3:
		k.box(Vector3(-12.2 + 1.1 * float(i), 0.5, -2.6), Vector3(1.0, 0.4, 1.0), Color("2d6aa0"))
	k.box(Vector3(-14.0, 0.18, -7.5), Vector3(0.9, 0.18, 1.1), Color("8a6a40"))                          # a pallet
	k.cylinder(Vector3(-11.4, 1.2, -9.4), 0.07, 5.0, 6, STEEL, 1, true)                              # yard lamp post
	k.box(Vector3(-11.4, 3.75, -9.1), Vector3(0.5, 0.12, 0.7), Color("e8e0b0"))
	return {"mesh": k.to_mesh(material()), "labels": labels}

# A small fuel station: pump islands next to the bay (at z = -7.6), a canopy over them, a kiosk behind. Road at z = -11.
static func fuel_station(price_text: String) -> Dictionary:
	var k := MeshKit.new()
	var labels: Array = []
	k.box(Vector3(0, -0.3, -2.0), Vector3(19.0, 0.8, 13.0), CONCRETE)                                 # forecourt slab, top at y = 0.1
	k.box(Vector3(0, 0.09, -7.2), Vector3(19.0, 0.04, 1.4), Color("2f7a7a"))                           # a teal strip by the road side
	for x in [-3.2, 3.2]:                                                                             # pump islands
		k.box(Vector3(x, 0.28, -7.6), Vector3(3.0, 0.36, 1.0), CONCRETE_DARK)
		k.box(Vector3(x, 0.4, -7.6), Vector3(3.0, 0.06, 1.0), YELLOW)
		for px in [-0.8, 0.8]:
			k.box(Vector3(x + px, 1.2, -7.6), Vector3(0.55, 1.5, 0.4), Color("e8e8e4"))                # a dispenser
			k.box(Vector3(x + px, 1.62, -7.82), Vector3(0.42, 0.34, 0.05), Color("1c2a2e"))             # its display
			k.box(Vector3(x + px, 0.75, -7.83), Vector3(0.45, 0.16, 0.06), Color("2f7a7a"))
			k.box(Vector3(x + px, 2.0, -7.6), Vector3(0.6, 0.12, 0.45), Color("2f7a7a"))
			k.cylinder(Vector3(x + px + 0.38, 1.25, -7.82), 0.04, 0.9, 6, BLACK, 1, true)              # hose
	k.box(Vector3(0, 5.2, -4.5), Vector3(17.0, 0.4, 8.6), Color("e8ece9"))                            # canopy slab
	k.box(Vector3(0, 5.2, -8.85), Vector3(17.0, 0.95, 0.2), Color("2f7a7a"))                           # fascia, road side
	k.box(Vector3(0, 5.2, -0.15), Vector3(17.0, 0.95, 0.2), Color("2f7a7a"))
	k.box(Vector3(0, 5.74, -4.5), Vector3(17.2, 0.1, 8.8), Color("c9d0cd"))
	for x in [-6.0, 0.0, 6.0]:
		k.box(Vector3(x, 2.7, -2.0), Vector3(0.45, 5.0, 0.45), Color("d6dad7"))                        # canopy columns
		k.box(Vector3(x, 0.4, -2.0), Vector3(0.6, 0.8, 0.6), YELLOW)
		k.box(Vector3(x, 4.9, -4.6), Vector3(0.3, 0.1, 0.3), Color("f4f1d6"))                          # canopy lights
	k.box(Vector3(0, 2.0, 4.0), Vector3(9.0, 3.8, 5.0), Color("e1ddcf"))                               # kiosk and shop
	k.box(Vector3(0, 3.98, 4.0), Vector3(9.6, 0.26, 5.6), Color("2f7a7a"))
	k.box(Vector3(0, 1.75, 1.46), Vector3(7.0, 1.5, 0.06), GLASS)
	k.box(Vector3(0, 0.85, 1.49), Vector3(7.2, 0.14, 0.12), Color("2f7a7a"))
	k.box(Vector3(11.0, 3.2, -2.0), Vector3(0.3, 6.4, 0.3), STEEL)                                    # roadside price pylon
	k.box(Vector3(11.0, 6.0, -2.0), Vector3(2.2, 1.6, 0.24), Color("e9e3cf"))
	k.box(Vector3(11.0, 6.0, -2.14), Vector3(2.0, 1.4, 0.06), Color("124f50"))
	k.box(Vector3(8.0, 1.0, 3.0), Vector3(2.4, 2.0, 2.4), Color("5d7a9a"))                              # a water tank block
	labels.append({"text": "FUEL STATION", "pos": Vector3(0, 5.2, -8.97), "size": 0.8, "col": Color("ffffff"), "flat": false, "tag": ""})
	labels.append({"text": "DIESEL\n" + price_text, "pos": Vector3(11.0, 6.0, -2.19), "size": 0.5, "col": Color("fff1b0"), "flat": false, "tag": "price"})
	labels.append({"text": "SHOP (fictional)", "pos": Vector3(0, 3.98, 1.17), "size": 0.3, "col": Color("ffffff"), "flat": false, "tag": ""})
	return {"mesh": k.to_mesh(material()), "labels": labels}

# The toll gantry over one carriageway. Pillars at x = x_left and x_right (outside the lanes), a truss between them
# carrying the sign, one signal and one tag reader per lane at lane_x[], and a canopy lamp bar. Faces -z (travel direction).
static func toll_gantry(x_left: float, x_right: float, lane_x: Array, fee_text: String, plaza: String) -> Dictionary:
	var k := MeshKit.new()
	var labels: Array = []
	var cx := (x_left + x_right) * 0.5
	var span := x_right - x_left
	var blue := Color("20407a")
	for x in [x_left, x_right]:
		k.box(Vector3(x, 3.8, 0.0), Vector3(0.6, 7.4, 0.6), blue)
		k.box(Vector3(x, 0.8, 0.0), Vector3(0.72, 1.6, 0.72), YELLOW)
		k.box(Vector3(x, 0.8, 0.0), Vector3(0.74, 0.28, 0.74), BLACK)
		k.box(Vector3(x, 0.8, 0.0), Vector3(1.0, 0.1, 1.0), CONCRETE_DARK)
	k.box(Vector3(cx, 7.1, 0.0), Vector3(span + 0.7, 1.1, 0.8), blue)                                 # main beam
	k.box(Vector3(cx, 6.5, 0.0), Vector3(span + 0.7, 0.14, 0.84), YELLOW)
	k.box(Vector3(cx, 7.72, 0.0), Vector3(span + 0.8, 0.12, 0.9), SLATE)
	k.box(Vector3(cx, 6.1, -0.45), Vector3(span * 0.72, 1.7, 0.14), Color("e9e3cf"))                    # sign frame
	k.box(Vector3(cx, 6.1, -0.54), Vector3(span * 0.72 - 0.2, 1.5, 0.06), Color("124f50"))              # sign board
	for x in lane_x:
		var lx: float = x
		k.box(Vector3(lx, 5.55, -0.5), Vector3(0.9, 0.7, 0.4), Color("1a1d21"))                          # lane signal housing
		k.box(Vector3(lx, 5.62, -0.74), Vector3(0.5, 0.36, 0.04), Color("37d672"))                       # green: pass
		k.box(Vector3(lx, 6.9, -0.5), Vector3(0.14, 1.2, 0.14), SLATE)
		k.box(Vector3(lx, 4.85, 0.0), Vector3(0.9, 0.3, 0.55), Color("2d3338"))                          # tag reader under the beam
		k.box(Vector3(lx, 4.67, 0.0), Vector3(0.7, 0.04, 0.4), Color("3a8ee6"))
		k.box(Vector3(lx, 5.2, 0.0), Vector3(0.1, 0.8, 0.1), SLATE)
	for i in 6:
		var x := x_left + span * (float(i) + 0.5) / 6.0
		k.box(Vector3(x, 6.34, 0.0), Vector3(0.22, 0.2, 0.7), SLATE)
	labels.append({"text": "TOLL PLAZA %s    FASTag" % plaza, "pos": Vector3(cx, 6.35, -0.6), "size": 0.62, "col": Color("fffbe6"), "flat": false, "tag": ""})
	labels.append({"text": fee_text, "pos": Vector3(cx, 5.85, -0.6), "size": 0.5, "col": Color("ffd24a"), "flat": false, "tag": ""})
	labels.append({"text": "TOLL PLAZA %s" % plaza, "pos": Vector3(cx, 6.35, 0.6), "size": 0.62, "col": Color("fffbe6"), "flat": false, "tag": "back"})
	k.box(Vector3(cx, 6.1, 0.45), Vector3(span * 0.72, 1.7, 0.14), Color("e9e3cf"))
	k.box(Vector3(cx, 6.1, 0.54), Vector3(span * 0.72 - 0.2, 1.5, 0.06), Color("124f50"))
	return {"mesh": k.to_mesh(material()), "labels": labels}

# Painted outline of a bay, drawn flat. `pts` are the four corners as Vector3 (x, y just above the road, z) in order.
static func bay_outline(pts: Array, col: Color) -> ArrayMesh:
	var k := MeshKit.new()
	for i in 4:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[(i + 1) % 4]
		var d := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		var n := Vector3(-d.z, 0.0, d.x) * 0.11
		k.quad(a - n, b - n, b + n, a + n, Vector3.UP, col)
	return k.to_mesh(material())
