extends RefCounted
# The truck model: an original, unbranded, Indian-style cab-over-engine rigid truck with a high painted goods body. The cab
# is a curved shell: cab_point() gives the place and direction of any point on it, and every panel, window, seam and band is
# a patch of that shell, so they all follow its curves. One draw call for the truck, one per wheel, one for the load
# (materials by vertex, see mesh_kit.gd and shaders/solid.gdshader). No logos and no real manufacturer's design.
#
# Truck space: forward is -z, up is +y, wheels rest on y = 0, the truck is 9 m long and 2.5 m wide.
# Caller: art.gd make_truck(), for the yard and the road scene. build() returns:
#   "root"    the node to place and turn in the world
#   "body"    chassis, cab and bed; the scene pitches and rolls it with the suspension
#   "wheels"  the hubs, left side front to back, then the right side (six with a third axle); the scene spins them
#             (rotation.x) and steers the front pair (rotation.y)
#   "freight" the tarpaulin load, shown only while cargo is on board

const MeshKit = preload("res://core/mesh_kit.gd")
const Look = preload("res://core/look.gd")
const TruckBodies = preload("res://core/truck_bodies.gd")

const PAINT := Color("c4571c")          # cab: marigold orange
const PAINT_DK := Color("7c2f12")
const CREAM := Color("e6d9b4")
const BLACK := Color("1d2023")
const STEEL := Color("7f878c")
const CHROME := Color("d4d8da")
const AMBER := Color("f59a16")
const RED := Color("b81a14")
const LAMP_WHITE := Color("f4ecd2")
const GLASS := Color("20282b")
const BLUE := Color("17506b")            # body boards
const BLUE_DK := Color("0f3446")
const YELLOW := Color("e2a51c")
const GREEN := Color("2c7a44")
const PINK := Color("c23a63")
const WOOD := Color("9a7650")
const PLATE := Color("e8b21e")
const TYRE := Color("26272a")
const RIM := Color("a9aeb1")
const TARP := Color("3f5f56")
const ROPE := Color("c9b98c")

const HW := 1.2                          # half the cab's width
const ZF := -4.5                         # its front face
const ZB := -2.12                        # its back
const Y0 := 1.02
const Y1 := 3.52
const ROOF_R := 0.26
const CORNER_R := 0.27
const TYRE_R := 0.51
const BED_Z0 := -1.82
const BED_Z1 := 4.46

static var _paint := PAINT
static var _paint_dk := PAINT_DK
static var _board := BLUE
static var _cache := {}                  # what was built -> meshes, so changing trucks never waits for one

const REAR_Z := {2: [2.4], 3: [1.78, 3.02]}

# opts: "body" (open, box, reefer, tanker, tipper, container), "paint", "board" (html colours), "axles" (2 or 3) and
# "scale". Nothing given is the first truck of the game. The result also has "scale" and "tyre_r" (as drawn).
static func build(parent: Node3D, opts := {}) -> Dictionary:
	var kind := String(opts.get("body", "open"))
	var axles := int(opts.get("axles", 2))
	var size := float(opts.get("scale", 1.0))
	var m := _meshes(kind, axles, Color(String(opts.get("paint", "c4571c"))), Color(String(opts.get("board", "17506b"))))
	var root := Node3D.new()
	parent.add_child(root)
	var frame_node := root
	if size != 1.0:                      # a smaller truck: everything inside the root is scaled, the root itself never is
		frame_node = Node3D.new()
		root.add_child(frame_node)
		frame_node.scale = Vector3.ONE * size
	var body := Node3D.new()
	frame_node.add_child(body)
	body.add_child(_holder(m["truck"]))
	_labels(body, kind)
	var wheels: Array = []
	for s: float in [-1.0, 1.0]:
		for z: float in [-2.6] + (REAR_Z[axles] as Array):
			var hub := Node3D.new()
			frame_node.add_child(hub)
			hub.position = Vector3(s * 1.01, TYRE_R, z)
			hub.add_child(_holder(m["wheel%d%d" % [int(s), int(z > 0.0)]]))
			wheels.append(hub)
	var freight := Node3D.new()
	body.add_child(freight)
	if m["load"] != null:
		freight.add_child(_holder(m["load"]))
	return {"root": root, "body": body, "wheels": wheels, "freight": freight, "scale": size, "tyre_r": TYRE_R * size}

static func _holder(mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	return mi

static func _meshes(kind: String, axles: int, paint: Color, board: Color) -> Dictionary:
	var key := "%s|%d|%s|%s" % [kind, axles, paint.to_html(), board.to_html()]
	if _cache.has(key):
		return _cache[key]
	_paint = paint
	_paint_dk = PAINT_DK if paint == PAINT else paint.darkened(0.42)
	_board = board
	var rear: Array = REAR_Z[axles]
	var k := MeshKit.new()
	_chassis(k, rear)
	_cab(k)
	if kind == "open":
		_bed(k)
	else:
		TruckBodies.add(k, kind, board, BED_Z0, BED_Z1)
	_rear(k, kind == "open", rear)
	k.shade_below(0.3, 1.5, 0.62)
	var out := {"truck": k.to_mesh(Look.solid()), "load": null}
	if kind == "open" or kind == "tipper":
		var l := MeshKit.new()
		if kind == "open":
			_tarp(l)
		else:
			TruckBodies.heap(l, BED_Z0, BED_Z1)
		out["load"] = l.to_mesh(Look.solid())
	for s: int in [-1, 1]:
		for dual: int in [0, 1]:
			var wk := "wheel%d%d" % [s, dual]
			if not _cache.has(wk):
				_cache[wk] = wheel_kit(float(s), dual == 1).to_mesh(Look.solid())
			out[wk] = _cache[wk]
	_cache[key] = out
	return out

# Builds every truck of the game's list now, so that no frame of the drive has to wait for one.
static func warm(models: Array) -> void:
	for o: Dictionary in models:
		_meshes(String(o.get("body", "open")), int(o.get("axles", 2)), Color(String(o.get("paint", "c4571c"))), Color(String(o.get("board", "17506b"))))

# ---------------------------------------------------------------- the cab's curved shell
# u runs round the cab from the middle of the front (0) to the right (+) and left (-), in metres along the surface.
# off lifts the point off the surface. Returns [position, normal].
static func cab_point(u: float, y: float, off := 0.0) -> Array:
	var t := clampf((y - (Y1 - ROOF_R)) / ROOF_R, 0.0, 1.0)
	var inset := ROOF_R * (1.0 - sqrt(maxf(1.0 - t * t, 0.0)))
	var rake := 0.20 * smoothstep(0.0, 1.0, (y - 2.0) / 1.5) - 0.03 * sin(clampf((y - Y0) / 1.1, 0.0, 1.0) * PI)
	var hw := HW - inset
	var zf := ZF + rake + inset
	var r := maxf(CORNER_R - inset * 0.6, 0.06)
	var flat := hw - r
	var s := signf(u)
	var a := absf(u)
	var lift := 0.12 * clampf((y - 2.0) * 2.0, 0.0, 1.0) * (1.0 - t) + t * 1.4
	var p: Vector3
	var n: Vector3
	if a <= flat:
		p = Vector3(u, y, zf + 0.035 * pow(a / flat, 2.0))         # the front is bowed a little
		n = Vector3(u * 0.05, lift, -1.0)
	elif a <= flat + r * PI * 0.5:
		var ang := (a - flat) / r
		p = Vector3(s * (flat + r * sin(ang)), y, zf + 0.035 + r * (1.0 - cos(ang)))
		n = Vector3(s * sin(ang), lift, -cos(ang))
	else:
		p = Vector3(s * hw, y, zf + 0.035 + r + (a - flat - r * PI * 0.5))
		n = Vector3(s, t * 1.4, 0.0)
	p.z = minf(p.z, ZB)                                            # the raked roof must not reach over the back wall
	n = n.normalized()
	return [p + n * off, n]

# The u of a point on the side of the cab at depth z.
static func side_u(z: float, y: float) -> float:
	var p: Vector3 = cab_point(3.0, y)[0]
	return 3.0 + (z - p.z)

# A patch of the shell between two u and two y values.
static func patch(k: MeshKit, u0: float, u1: float, y0: float, y1: float, off: float, nu: int, ny: int, col: Color) -> void:
	for i in nu:
		for j in ny:
			var a := cab_point(lerpf(u0, u1, float(i) / nu), lerpf(y0, y1, float(j) / ny), off)
			var b := cab_point(lerpf(u0, u1, float(i + 1) / nu), lerpf(y0, y1, float(j) / ny), off)
			var c := cab_point(lerpf(u0, u1, float(i + 1) / nu), lerpf(y0, y1, float(j + 1) / ny), off)
			var d := cab_point(lerpf(u0, u1, float(i) / nu), lerpf(y0, y1, float(j + 1) / ny), off)
			k.smooth_quad(a[0], b[0], c[0], d[0], a[1], b[1], c[1], d[1], col)

# Four thin strips round a patch: seams and rubber seals.
static func frame(k: MeshKit, u0: float, u1: float, y0: float, y1: float, w: float, off: float, nu: int, col: Color) -> void:
	patch(k, u0 - w, u1 + w, y0 - w, y0, off, nu, 1, col)
	patch(k, u0 - w, u1 + w, y1, y1 + w, off, nu, 1, col)
	patch(k, u0 - w, u0, y0, y1, off, 1, 3, col)
	patch(k, u1, u1 + w, y0, y1, off, 1, 3, col)

static func _cab(k: MeshKit) -> void:
	k.kind = MeshKit.M_PAINT
	# the painted shell: front, corners, sides, then the back wall and the roof
	var us: Array[float] = [-3.42, -2.6, -1.9, -1.36, -1.22, -1.08, -0.93, -0.5, 0.0, 0.5, 0.93, 1.08, 1.22, 1.36, 1.9, 2.6, 3.42]
	var ys: Array[float] = [Y0, 1.3, 1.7, 2.1, 2.5, 2.9, 3.26, 3.36, 3.44, 3.49, Y1 - 0.001]
	for i in us.size() - 1:
		for j in ys.size() - 1:
			patch(k, us[i], us[i + 1], ys[j], ys[j + 1], 0.0, 1, 1, _paint if j > 0 else _paint_dk)
	k.quad(Vector3(-0.94, Y1, -4.02), Vector3(0.94, Y1, -4.02), Vector3(0.94, Y1, ZB), Vector3(-0.94, Y1, ZB), Vector3.UP, _paint)
	k.quad(Vector3(-HW, Y0, ZB), Vector3(HW, Y0, ZB), Vector3(HW, 3.26, ZB), Vector3(-HW, 3.26, ZB), Vector3.BACK, _paint)
	k.quad(Vector3(-HW, 3.26, ZB), Vector3(HW, 3.26, ZB), Vector3(0.94, Y1, ZB), Vector3(-0.94, Y1, ZB), Vector3.BACK, _paint)
	# a cream band with thin yellow lines round the waist
	patch(k, -3.38, 3.38, 1.98, 2.12, 0.014, 44, 2, CREAM)
	patch(k, -3.38, 3.38, 2.13, 2.15, 0.014, 44, 1, YELLOW)
	patch(k, -3.38, 3.38, 1.95, 1.97, 0.014, 44, 1, YELLOW)
	# windscreen wrapped into the corners, in a black seal; a dark shade band at its top
	k.kind = MeshKit.M_RUBBER
	patch(k, -1.13, 1.13, 2.20, 3.21, 0.006, 14, 4, BLACK)
	k.kind = MeshKit.M_GLASS
	patch(k, -1.08, 1.08, 2.25, 3.16, 0.012, 14, 4, GLASS)
	k.kind = MeshKit.M_PLAIN
	patch(k, -1.06, 1.06, 3.00, 3.15, 0.014, 14, 1, Color("0e1113"))
	for x: float in [-0.95, -0.02]:                                     # wipers
		var foot: Vector3 = cab_point(x + 0.05, 2.22, 0.03)[0]
		var tip: Vector3 = cab_point(x + 0.62, 2.80, 0.03)[0]
		k.tube(PackedVector3Array([foot, tip]), 0.011, 4, BLACK)
		k.tube(PackedVector3Array([cab_point(x + 0.42, 2.42, 0.022)[0], cab_point(x + 0.80, 3.0, 0.022)[0]]), 0.009, 4, BLACK)
	# grille: a dark opening with chrome slats and frame
	k.kind = MeshKit.M_PLAIN
	patch(k, -0.70, 0.70, 1.30, 1.90, 0.022, 12, 6, Color("121416"))
	k.kind = MeshKit.M_CHROME
	for j in 6:
		var y := 1.36 + j * 0.096
		var face: Vector3 = cab_point(0.0, y)[0]
		k.bevel_box(Vector3(0, y, face.z - 0.035), Vector3(1.36, 0.036, 0.035), 0.012, CHROME)
	frame(k, -0.70, 0.70, 1.30, 1.90, 0.035, 0.03, 6, CHROME)
	# visor over the windscreen with marker lamps, and a board above it
	k.kind = MeshKit.M_PAINT
	k.bevel_box(Vector3(0, 3.27, -4.47), Vector3(2.28, 0.07, 0.36), 0.03, _paint_dk)
	k.bevel_box(Vector3(0, 3.60, -4.02), Vector3(1.72, 0.26, 0.07), 0.02, BLUE)
	k.kind = MeshKit.M_CHROME
	k.bevel_box(Vector3(0, 3.60, -3.99), Vector3(1.80, 0.32, 0.05), 0.015, CHROME)
	k.kind = MeshKit.M_LAMP
	for x: float in [-0.98, -0.5, 0.0, 0.5, 0.98]:
		k.bevel_box(Vector3(x, 3.325, -4.55), Vector3(0.11, 0.05, 0.07), 0.018, AMBER)
	# bumper: a deep painted steel one with chrome corners, fog lamps, plate and tassels
	k.kind = MeshKit.M_PAINT
	k.bevel_box(Vector3(0, 0.80, -4.60), Vector3(2.46, 0.40, 0.20), 0.06, CREAM)
	k.kind = MeshKit.M_PLAIN
	k.bevel_box(Vector3(0, 1.03, -4.46), Vector3(2.30, 0.10, 0.18), 0.02, BLACK)
	for q in 7:                                                          # red and white chevrons along the bumper's foot
		k.quad(Vector3(-1.12 + q * 0.32, 0.655, -4.703), Vector3(-0.96 + q * 0.32, 0.655, -4.703), Vector3(-0.90 + q * 0.32, 0.72, -4.703), Vector3(-1.06 + q * 0.32, 0.72, -4.703), Vector3.FORWARD, RED)
	k.quad(Vector3(-0.28, 0.76, -4.705), Vector3(0.28, 0.76, -4.705), Vector3(0.28, 0.90, -4.705), Vector3(-0.28, 0.90, -4.705), Vector3.FORWARD, PLATE)
	for s: float in [-1.0, 1.0]:
		# headlamp: a dark pod, a chrome bowl, the lens
		var lamp_at: Vector3 = cab_point(s * 0.93, 1.58)[0]
		var z := lamp_at.z
		k.kind = MeshKit.M_PLAIN
		k.bevel_box(Vector3(s * 0.94, 1.58, z - 0.01), Vector3(0.40, 0.40, 0.14), 0.05, BLACK)
		k.kind = MeshKit.M_CHROME
		k.lathe(Vector3(s * 0.94, 1.60, z - 0.075), PackedVector2Array([Vector2(0.165, 0.02), Vector2(0.165, -0.02), Vector2(0.14, -0.03), Vector2(0.125, -0.012)]), 18, CHROME, 2)
		k.kind = MeshKit.M_LAMP
		k.lathe(Vector3(s * 0.94, 1.60, z - 0.075), PackedVector2Array([Vector2(0.128, -0.008), Vector2(0.10, -0.03), Vector2(0.05, -0.042), Vector2(0.0, -0.045)]), 16, LAMP_WHITE, 2)
		patch(k, s * 1.12, s * 1.30, 1.42, 1.74, 0.018, 3, 1, AMBER)
		k.lathe(Vector3(s * 0.72, 0.80, -4.70), PackedVector2Array([Vector2(0.075, 0.0), Vector2(0.06, -0.02), Vector2(0.0, -0.028)]), 12, LAMP_WHITE, 2)
		# door: seam, window with seal, lower mould, handle, step and grab rail
		var u0 := s * side_u(-4.02, 2.0)
		var u1 := s * side_u(-2.92, 2.0)
		k.kind = MeshKit.M_PLAIN
		var ua := minf(u0, u1)
		var ub := maxf(u0, u1)
		frame(k, ua, ub, 1.14, 3.20, 0.012, 0.003, 1, Color("3a1a0c"))
		k.kind = MeshKit.M_RUBBER
		patch(k, ua + 0.06, ub - 0.06, 2.30, 3.14, 0.005, 2, 3, BLACK)
		k.kind = MeshKit.M_GLASS
		patch(k, ua + 0.10, ub - 0.10, 2.34, 3.10, 0.010, 2, 3, GLASS)
		k.kind = MeshKit.M_CHROME
		k.bevel_box(Vector3(s * (HW + 0.03), 1.86, -3.08), Vector3(0.05, 0.04, 0.18), 0.014, CHROME)
		k.tube(PackedVector3Array([Vector3(s * 1.21, 1.35, -2.78), Vector3(s * 1.27, 1.40, -2.78), Vector3(s * 1.27, 2.70, -2.78), Vector3(s * 1.21, 2.75, -2.78)]), 0.016, 5, CHROME)
		k.kind = MeshKit.M_STEEL
		for y: float in [0.86, 0.50]:
			k.bevel_box(Vector3(s * 1.10, y, -3.62), Vector3(0.28, 0.05, 0.56), 0.015, Color("4b5256"))
		k.box(Vector3(s * 0.98, 0.72, -3.40), Vector3(0.04, 0.60, 0.06), BLACK)
		k.box(Vector3(s * 0.98, 0.72, -3.84), Vector3(0.04, 0.60, 0.06), BLACK)
		# wing mirrors on a tube frame: a tall main glass and a small wide-angle one
		k.kind = MeshKit.M_PLAIN
		k.tube(PackedVector3Array([Vector3(s * 1.15, 3.16, -4.12), Vector3(s * 1.60, 3.20, -4.18), Vector3(s * 1.62, 2.28, -4.18), Vector3(s * 1.18, 2.24, -4.12)]), 0.016, 5, BLACK)
		k.bevel_box(Vector3(s * 1.62, 2.86, -4.16), Vector3(0.24, 0.50, 0.09), 0.035, BLACK)
		k.bevel_box(Vector3(s * 1.62, 2.44, -4.16), Vector3(0.24, 0.24, 0.09), 0.035, BLACK)
		k.kind = MeshKit.M_CHROME
		k.quad(Vector3(s * 1.62 - 0.10, 2.64, -4.112), Vector3(s * 1.62 + 0.10, 2.64, -4.112), Vector3(s * 1.62 + 0.10, 3.08, -4.112), Vector3(s * 1.62 - 0.10, 3.08, -4.112), Vector3.BACK, Color("9fb0b8"))
		k.quad(Vector3(s * 1.62 - 0.10, 2.35, -4.112), Vector3(s * 1.62 + 0.10, 2.35, -4.112), Vector3(s * 1.62 + 0.10, 2.53, -4.112), Vector3(s * 1.62 - 0.10, 2.53, -4.112), Vector3.BACK, Color("9fb0b8"))
		# black tassels hung from the bumper ends, against the evil eye
		k.kind = MeshKit.M_RUBBER
		k.lathe(Vector3(s * 1.12, 0.38, -4.66), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.05, 0.0), Vector2(0.035, 0.18), Vector2(0.015, 0.24), Vector2(0.0, 0.25)]), 7, Color("141414"), 1)
	# roof: a ladder rack, two air horns
	k.kind = MeshKit.M_STEEL
	for x: float in [-0.75, 0.75]:
		k.tube(PackedVector3Array([Vector3(x, 3.50, -3.80), Vector3(x, 3.66, -3.72), Vector3(x, 3.66, -2.30), Vector3(x, 3.50, -2.22)]), 0.018, 5, STEEL)
	for z: float in [-3.4, -2.9, -2.4]:
		k.tube(PackedVector3Array([Vector3(-0.75, 3.66, z), Vector3(0.75, 3.66, z)]), 0.015, 4, STEEL)
	k.kind = MeshKit.M_CHROME
	for x: float in [-0.30, -0.12]:
		k.lathe(Vector3(x, 3.60, -3.45), PackedVector2Array([Vector2(0.018, 0.5), Vector2(0.018, 0.1), Vector2(0.03, 0.0), Vector2(0.06, -0.08)]), 8, CHROME, 2)

# ---------------------------------------------------------------- chassis and running gear
static func _chassis(k: MeshKit, rear: Array) -> void:
	var third := rear.size() > 1
	k.kind = MeshKit.M_STEEL
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(s * 0.45, 0.88, 0.2), Vector3(0.10, 0.26, 8.3), BLACK)                      # frame rails
		for z: float in [-2.6] + rear:                                                               # leaf springs
			for q in 4:
				k.box(Vector3(s * 0.62, 0.62 + q * 0.035, z), Vector3(0.09, 0.025, 1.25 - q * 0.24), Color("3b4043"))
	for z: float in [-3.7, -1.9, -0.2, 1.4, 3.2]:
		k.box(Vector3(0, 0.9, z), Vector3(0.9, 0.12, 0.14), BLACK)
	k.cylinder(Vector3(0, TYRE_R, -2.6), 0.07, 1.8, 8, BLACK, 0)
	for z: float in rear:
		k.cylinder(Vector3(0, TYRE_R, z), 0.09, 1.8, 8, BLACK, 0)
		k.lathe(Vector3(0, 0.51, z), PackedVector2Array([Vector2(0.0, -0.25), Vector2(0.16, -0.2), Vector2(0.24, 0.0), Vector2(0.16, 0.2), Vector2(0.0, 0.25)]), 12, Color("2c3134"), 2)
	k.cylinder(Vector3(0, 0.66, 0.7), 0.05, 3.2, 8, Color("33383b"), 2)
	# fuel tank with straps on the right, battery box and toolbox on the left, exhaust
	k.lathe(Vector3(0.86, 0.70, -0.95), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.25, 0.0), Vector2(0.28, 0.03), Vector2(0.28, 1.25), Vector2(0.25, 1.28), Vector2(0.0, 1.28)]), 18, Color("8d9498"), 2)
	for z: float in [-0.65, -0.05]:
		k.lathe(Vector3(0.86, 0.70, z), PackedVector2Array([Vector2(0.29, 0.0), Vector2(0.29, 0.05)]), 18, BLACK, 2)
	k.bevel_box(Vector3(-0.86, 0.72, -0.75), Vector3(0.48, 0.42, 0.62), 0.03, Color("33393c"))
	k.bevel_box(Vector3(-0.86, 0.72, 0.15), Vector3(0.48, 0.40, 0.85), 0.03, YELLOW)
	k.lathe(Vector3(-0.30, 0.55, 0.3), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.12, 0.02), Vector2(0.13, 0.1), Vector2(0.13, 0.8), Vector2(0.12, 0.88), Vector2(0.0, 0.9)]), 12, Color("5b5148"), 2)
	# side guards between the wheels
	for s: float in [-1.0, 1.0]:
		for y: float in [0.62, 0.86]:
			k.bevel_box(Vector3(s * 1.18, y, 0.15 if third else 0.55), Vector3(0.04, 0.09, 1.7 if third else 2.3), 0.012, Color("9ba1a4"))
	# wheel arches and mudguards
	k.kind = MeshKit.M_RUBBER
	for s: float in [-1.0, 1.0]:
		k.arc_band(-2.6, TYRE_R, 0.57, 0.60, minf(s * 0.82, s * 1.23), maxf(s * 0.82, s * 1.23), 8.0, 172.0, 14, BLACK)
		for z: float in rear:
			k.arc_band(z, TYRE_R, 0.57, 0.60, minf(s * 0.72, s * 1.24), maxf(s * 0.72, s * 1.24), 8.0, 172.0, 14, BLACK)

# ---------------------------------------------------------------- the goods body
# A flower painted on a board: petals round a centre. `out` is the way the board faces, `right` runs along it.
static func _flower(k: MeshKit, at: Vector3, right: Vector3, out: Vector3, r: float, petal: Color, heart: Color) -> void:
	var up := Vector3.UP
	for j in 8:
		var a := TAU * j / 8.0
		var d := right * cos(a) + up * sin(a)
		var e := right * -sin(a) + up * cos(a)
		k.quad(at + d * r * 0.2, at + d * r * 0.62 + e * r * 0.24, at + d * r, at + d * r * 0.62 - e * r * 0.24, out, petal if j % 2 == 0 else petal.lightened(0.18))
	for j in 8:
		var a := TAU * j / 8.0
		var b := TAU * (j + 1) / 8.0
		k.tri(at + out * 0.002, at + out * 0.002 + (right * cos(a) + up * sin(a)) * r * 0.26, at + out * 0.002 + (right * cos(b) + up * sin(b)) * r * 0.26, out, heart)

static func _bed(k: MeshKit) -> void:
	var zm := (BED_Z0 + BED_Z1) * 0.5
	var run := BED_Z1 - BED_Z0
	k.kind = MeshKit.M_STEEL
	for q in 8:
		k.box(Vector3(0, 1.06, BED_Z0 + 0.3 + q * 0.82), Vector3(2.36, 0.10, 0.08), BLACK)
	k.kind = MeshKit.M_PLANKS
	for j in 8:
		var tone := 0.86 + 0.07 * float((j * 5) % 4)
		k.box(Vector3(-1.05 + j * 0.30, 1.17, zm), Vector3(0.292, 0.12, run - 0.06), Color(WOOD.r * tone, WOOD.g * tone, WOOD.b * tone))
	for s: float in [-1.0, 1.0]:
		var out := Vector3(s, 0, 0)
		var x := s * 1.22
		k.kind = MeshKit.M_PAINT
		k.box(Vector3(x, 1.20, zm), Vector3(0.09, 0.16, run), YELLOW)                                  # bottom rail
		for q in 3:                                                                                      # three boards with gaps
			k.box(Vector3(x, 1.45 + q * 0.335, zm), Vector3(0.045, 0.315, run - 0.04), _board)
		k.bevel_box(Vector3(x, 2.33, zm), Vector3(0.10, 0.09, run), 0.02, YELLOW)                       # top rail
		k.kind = MeshKit.M_STEEL
		for q in 8:
			k.bevel_box(Vector3(s * 1.25, 1.75, BED_Z0 + 0.05 + q * (run - 0.10) / 7.0), Vector3(0.05, 1.08, 0.075), 0.012, RED)
		k.kind = MeshKit.M_PAINT
		for q in 7:                                                                                      # a painted panel in every bay
			var z := BED_Z0 + 0.05 + (q + 0.5) * (run - 0.10) / 7.0
			var face := s * 1.2445
			k.quad(Vector3(face, 1.32, z - 0.34), Vector3(face, 1.32, z + 0.34), Vector3(face, 1.585, z + 0.34), Vector3(face, 1.585, z - 0.34), out, _board.darkened(0.35))
			k.quad(Vector3(face, 1.99, z - 0.34), Vector3(face, 1.99, z + 0.34), Vector3(face, 2.25, z + 0.34), Vector3(face, 2.25, z - 0.34), out, CREAM)
			_flower(k, Vector3(face + s * 0.003, 1.785, z), Vector3(0, 0, 1), out, 0.145, PINK if q % 2 == 0 else YELLOW, CREAM if q % 2 == 0 else RED)
			for e: float in [-0.23, 0.0, 0.23]:                                                           # a row of small diamonds on the cream band
				var c := Vector3(face + s * 0.003, 2.12, z + e)
				k.quad(c + Vector3(0, 0, -0.08), c + Vector3(0, 0.08, 0), c + Vector3(0, 0, 0.08), c + Vector3(0, -0.08, 0), out, GREEN if e != 0.0 else RED)
	# headboard: boards to the height of the cab, then a guard of bars
	k.kind = MeshKit.M_PAINT
	for q in 3:
		k.box(Vector3(0, 1.45 + q * 0.335, BED_Z0), Vector3(2.44, 0.315, 0.05), _board)
	k.bevel_box(Vector3(0, 2.33, BED_Z0), Vector3(2.5, 0.09, 0.10), 0.02, YELLOW)
	k.kind = MeshKit.M_STEEL
	for x: float in [-1.2, -0.8, -0.4, 0.0, 0.4, 0.8, 1.2]:
		k.tube(PackedVector3Array([Vector3(x, 2.3, BED_Z0), Vector3(x, 3.30, BED_Z0)]), 0.022, 6, RED)
	k.tube(PackedVector3Array([Vector3(-1.2, 3.30, BED_Z0), Vector3(1.2, 3.30, BED_Z0)]), 0.028, 6, YELLOW)
	k.tube(PackedVector3Array([Vector3(-1.2, 2.82, BED_Z0), Vector3(1.2, 2.82, BED_Z0)]), 0.018, 6, RED)

# ---------------------------------------------------------------- tailboard, lamps, plate, under-run bar, mud flaps
static func _rear(k: MeshKit, tailboard: bool, axle_z: Array) -> void:
	if tailboard:
		_tailboard(k)
	var out := Vector3.BACK
	var dz := 0.50 if axle_z.size() > 1 else 0.0             # the mud flaps hang behind the last axle
	_tail_lamps(k, out, dz)

static func _tailboard(k: MeshKit) -> void:
	var zf := BED_Z1 + 0.030                                                                          # the board's outer face
	var out := Vector3.BACK
	k.kind = MeshKit.M_PAINT
	k.box(Vector3(0, 1.77, BED_Z1), Vector3(2.46, 1.06, 0.06), _board)
	k.bevel_box(Vector3(0, 2.33, BED_Z1), Vector3(2.52, 0.10, 0.11), 0.025, YELLOW)
	k.box(Vector3(0, 1.21, BED_Z1), Vector3(2.52, 0.14, 0.10), YELLOW)
	# two painted panels with a border, a lotus each, and the words between them (see _labels)
	for s: float in [-1.0, 1.0]:
		k.quad(Vector3(s * 0.93 - 0.24, 1.32, zf + 0.002), Vector3(s * 0.93 + 0.24, 1.32, zf + 0.002), Vector3(s * 0.93 + 0.24, 2.24, zf + 0.002), Vector3(s * 0.93 - 0.24, 2.24, zf + 0.002), out, CREAM)
		k.quad(Vector3(s * 0.93 - 0.21, 1.35, zf + 0.004), Vector3(s * 0.93 + 0.21, 1.35, zf + 0.004), Vector3(s * 0.93 + 0.21, 2.21, zf + 0.004), Vector3(s * 0.93 - 0.21, 2.21, zf + 0.004), out, GREEN)
		_flower(k, Vector3(s * 0.93, 1.98, zf + 0.007), Vector3.RIGHT, out, 0.17, PINK, YELLOW)
		_flower(k, Vector3(s * 0.93, 1.56, zf + 0.007), Vector3.RIGHT, out, 0.17, YELLOW, RED)
	k.quad(Vector3(-0.64, 1.98, zf + 0.002), Vector3(0.64, 1.98, zf + 0.002), Vector3(0.64, 2.24, zf + 0.002), Vector3(-0.64, 2.24, zf + 0.002), out, RED)
	k.quad(Vector3(-0.64, 1.32, zf + 0.002), Vector3(0.64, 1.32, zf + 0.002), Vector3(0.64, 1.93, zf + 0.002), Vector3(-0.64, 1.93, zf + 0.002), out, _board.darkened(0.35))
	# steel posts, hinges, latch rods and chains
	k.kind = MeshKit.M_STEEL
	for s: float in [-1.0, 1.0]:
		k.bevel_box(Vector3(s * 1.23, 1.78, BED_Z1 + 0.02), Vector3(0.09, 1.14, 0.12), 0.015, RED)
		k.bevel_box(Vector3(s * 0.67, 1.77, zf + 0.012), Vector3(0.045, 1.02, 0.025), 0.008, STEEL)
		k.tube(PackedVector3Array([Vector3(s * 1.20, 2.26, zf + 0.04), Vector3(s * 1.05, 1.98, zf + 0.055), Vector3(s * 0.72, 1.86, zf + 0.05)]), 0.012, 4, CHROME)
		for y: float in [1.27, 2.27]:
			k.bevel_box(Vector3(s * 0.67, y, zf + 0.02), Vector3(0.12, 0.07, 0.05), 0.012, BLACK)

static func _tail_lamps(k: MeshKit, out: Vector3, dz: float) -> void:
	k.kind = MeshKit.M_STEEL
	k.bevel_box(Vector3(0, 0.98, 4.42), Vector3(2.46, 0.24, 0.10), 0.02, Color("2a2e31"))
	k.kind = MeshKit.M_PLAIN
	k.quad(Vector3(-0.27, 0.90, 4.4735), Vector3(0.27, 0.90, 4.4735), Vector3(0.27, 1.06, 4.4735), Vector3(-0.27, 1.06, 4.4735), out, PLATE)
	for s: float in [-1.0, 1.0]:
		k.kind = MeshKit.M_LAMP
		k.lathe(Vector3(s * 1.08, 0.98, 4.47), PackedVector2Array([Vector2(0.0, 0.035), Vector2(0.05, 0.030), Vector2(0.078, 0.0)]), 14, RED, 2)
		k.lathe(Vector3(s * 0.88, 0.98, 4.47), PackedVector2Array([Vector2(0.0, 0.035), Vector2(0.05, 0.030), Vector2(0.078, 0.0)]), 14, AMBER, 2)
		k.lathe(Vector3(s * 0.70, 0.98, 4.47), PackedVector2Array([Vector2(0.0, 0.030), Vector2(0.04, 0.025), Vector2(0.06, 0.0)]), 12, LAMP_WHITE, 2)
		k.kind = MeshKit.M_CHROME
		for x: float in [1.08, 0.88]:
			k.lathe(Vector3(s * x, 0.98, 4.47), PackedVector2Array([Vector2(0.076, 0.012), Vector2(0.092, 0.010), Vector2(0.095, 0.0)]), 14, CHROME, 2)
		k.kind = MeshKit.M_RUBBER
		k.box(Vector3(s * 1.0, 0.42, 3.12 + dz), Vector3(0.56, 0.52, 0.025), BLACK)                         # mud flaps with a painted edge
		k.kind = MeshKit.M_PAINT
		k.box(Vector3(s * 1.0, 0.26, 3.137 + dz), Vector3(0.50, 0.06, 0.012), YELLOW)
		_flower(k, Vector3(s * 1.0, 0.47, 3.136 + dz), Vector3.RIGHT, out, 0.12, RED, CREAM)
		k.kind = MeshKit.M_STEEL
		k.box(Vector3(s * 0.80, 0.74, 4.32), Vector3(0.07, 0.34, 0.07), BLACK)
	k.bevel_box(Vector3(0, 0.56, 4.36), Vector3(2.34, 0.13, 0.08), 0.02, Color("2a2e31"))
	k.kind = MeshKit.M_SIGN
	for j in 9:
		k.quad(Vector3(-1.12 + j * 0.25, 0.515, 4.4025), Vector3(-0.90 + j * 0.25, 0.515, 4.4025), Vector3(-0.90 + j * 0.25, 0.605, 4.4025), Vector3(-1.12 + j * 0.25, 0.605, 4.4025), out, RED if j % 2 == 0 else Color("e4e2d6"))
	if dz > 0.0:
		return
	# the spare wheel under the tail
	k.kind = MeshKit.M_RUBBER
	k.lathe(Vector3(0, 0.62, 3.65), PackedVector2Array([Vector2(0.24, 0.0), Vector2(0.44, 0.02), Vector2(0.48, 0.10), Vector2(0.44, 0.20), Vector2(0.24, 0.22)]), 16, TYRE, 1)

static func _label(parent: Node3D, text: String, pos: Vector3, unit: float, col: Color, turn := 0.0) -> void:
	var lb := Label3D.new()
	lb.font_size = 48
	lb.pixel_size = unit
	lb.text = text
	lb.outline_size = 0
	lb.modulate = col
	lb.shaded = true
	lb.double_sided = false
	parent.add_child(lb)
	lb.position = pos
	lb.rotation.y = turn

static func _labels(body: Node3D, kind: String) -> void:
	if kind == "open":
		_label(body, "HORN OK PLEASE", Vector3(0, 2.11, BED_Z1 + 0.035), 0.0032, CREAM)
		_label(body, "KEEP DISTANCE", Vector3(0, 1.76, BED_Z1 + 0.035), 0.0034, YELLOW)
		_label(body, "USE DIPPER AT NIGHT", Vector3(0, 1.50, BED_Z1 + 0.035), 0.0023, CREAM)
	else:
		for l: Array in TruckBodies.words(kind, BED_Z1):
			_label(body, String(l[0]), l[1], float(l[2]), l[3], float(l[4]))
	_label(body, "KA 00 0000", Vector3(0, 0.98, 4.476), 0.0019, Color("151515"))
	_label(body, "KA 00 0000", Vector3(0, 0.83, -4.709), 0.0019, Color("151515"), PI)
	_label(body, "GOODS CARRIER", Vector3(0, 3.60, -4.060), 0.0042, CREAM, PI)

# ---------------------------------------------------------------- tarpaulin load, roped down
static func _tarp(k: MeshKit) -> void:
	k.kind = MeshKit.M_PLAIN
	var rings: Array = []
	var steps := 17
	for j in steps:                                  # sagging between the ropes, bulging over the load
		var t := float(j) / (steps - 1)
		var z := lerpf(BED_Z0 + 0.06, BED_Z1 - 0.06, t)
		var sag := 0.05 * absf(sin(t * PI * 5.0))
		var end := 0.12 * (1.0 - smoothstep(0.0, 0.08, minf(t, 1.0 - t)))
		var ring: Array = []
		for pt: Vector2 in [Vector2(-1.17, 2.10), Vector2(-1.19, 2.52), Vector2(-1.08, 2.88), Vector2(-0.80, 3.08), Vector2(-0.40, 3.17), Vector2(0.0, 3.20), Vector2(0.40, 3.16), Vector2(0.80, 3.09), Vector2(1.08, 2.87), Vector2(1.19, 2.52), Vector2(1.17, 2.10)]:
			var up := clampf((pt.y - 2.1) / 1.1, 0.0, 1.0)
			ring.append(Vector3(pt.x * (1.0 + sag * 0.4 - end * 0.3), pt.y + (sag * 1.3 - end) * up + 0.02 * sin(j * 2.3 + pt.x * 5.0) * up, z))
		rings.append(ring)
	k.loft(rings, TARP, true)
	for e: int in [0, steps - 1]:
		var ring: Array = rings[e]
		for q in ring.size() - 2:
			k.tri(ring[0], ring[q + 1], ring[q + 2], Vector3(0, 0, -1 if e == 0 else 1), TARP.darkened(0.1))
	for q in 4:                                      # ropes in the valleys
		var ring: Array = rings[roundi((q + 1) * (steps - 1) / 5.0)]
		var pts := PackedVector3Array()
		for p: Vector3 in ring:
			pts.append(Vector3(p.x * 1.012, p.y + 0.012, p.z))
		k.tube(pts, 0.014, 4, ROPE)

# ---------------------------------------------------------------- wheels
# One hub's mesh. `outward` is +1 for a right-hand wheel and -1 for a left-hand wheel; rear hubs carry a twin tyre.
static func wheel_kit(outward: float, dual: bool) -> MeshKit:
	var k := MeshKit.new()
	if dual:
		_tyre(k, -0.135, 0.25)
		_tyre(k, 0.135, 0.25)
		_rim(k, 0.135 * outward, 0.25, outward, true)
	else:
		_tyre(k, 0.0, 0.29)
		_rim(k, 0.0, 0.29, outward, false)
	return k

static func _tyre(k: MeshKit, cx: float, width: float) -> void:
	var w := width * 0.5
	k.kind = MeshKit.M_RUBBER
	k.lathe(Vector3(cx, 0, 0), PackedVector2Array([Vector2(0.30, -w * 0.86), Vector2(0.40, -w), Vector2(0.475, -w * 0.94), Vector2(TYRE_R, -w * 0.72),
		Vector2(TYRE_R, w * 0.72), Vector2(0.475, w * 0.94), Vector2(0.40, w), Vector2(0.30, w * 0.86)]), 26, TYRE)
	for j in 26:                                     # tread blocks across the shoulders
		var a := TAU * j / 26.0
		var d := Vector3(0, sin(a), cos(a))
		var e := Vector3(0, cos(a), -sin(a))
		for s: float in [-1.0, 1.0]:
			var x := cx + s * w * 0.42
			k.quad(Vector3(x - w * 0.3, 0, 0) + d * (TYRE_R + 0.0005) - e * 0.014, Vector3(x + w * 0.3, 0, 0) + d * (TYRE_R + 0.0005) - e * 0.014,
				Vector3(x + w * 0.3, 0, 0) + d * (TYRE_R + 0.0005) + e * 0.014, Vector3(x - w * 0.3, 0, 0) + d * (TYRE_R + 0.0005) + e * 0.014, d, Color("0d0e0f"))

static func _rim(k: MeshKit, cx: float, width: float, outward: float, deep: bool) -> void:
	var w := width * 0.5
	var f := cx + outward * w * 0.86                  # the plane of the rim's edge
	k.kind = MeshKit.M_STEEL
	var disc := -0.13 if deep else -0.02              # rear discs sit deep, front ones stand out
	var pts := PackedVector2Array([Vector2(0.305, 0.0), Vector2(0.285, 0.004), Vector2(0.265, -0.035), Vector2(0.25, disc), Vector2(0.17, disc + 0.02), Vector2(0.115, disc + 0.03)])
	var prof := PackedVector2Array()
	for p in pts:
		prof.append(Vector2(p.x, p.y * outward))
	_disc(k, Vector3(f, 0, 0), prof, outward, 22, RIM)
	k.kind = MeshKit.M_PAINT
	var hub := PackedVector2Array()
	for p: Vector2 in [Vector2(0.115, disc + 0.03), Vector2(0.10, disc + 0.10), Vector2(0.07, disc + 0.13), Vector2(0.0, disc + 0.135)]:
		hub.append(Vector2(p.x, p.y * outward))
	_disc(k, Vector3(f, 0, 0), hub, outward, 14, RED)
	k.kind = MeshKit.M_PLAIN
	for j in 8:                                      # dark hand holes and bright wheel nuts, so the spin can be seen
		var a := TAU * (j + 0.5) / 8.0
		var d := Vector3(0, sin(a), cos(a))
		var e := Vector3(0, cos(a), -sin(a))
		var at := Vector3(f + outward * (disc + 0.018), 0, 0) + d * 0.215
		k.quad(at - e * 0.028 - d * 0.018, at + e * 0.028 - d * 0.018, at + e * 0.028 + d * 0.018, at - e * 0.028 + d * 0.018, Vector3(outward, 0, 0), Color("0c0d0e"))
	k.kind = MeshKit.M_CHROME
	for j in 8:
		var a := TAU * j / 8.0
		k.box(Vector3(f + outward * (disc + 0.035), sin(a) * 0.145, cos(a) * 0.145), Vector3(0.03, 0.026, 0.026), CHROME)

# A lathed disc that always faces outward along x.
static func _disc(k: MeshKit, at: Vector3, prof: PackedVector2Array, outward: float, sides: int, col: Color) -> void:
	for q in prof.size() - 1:
		var p0 := prof[q]
		var p1 := prof[q + 1]
		var d := p1 - p0
		var nr := Vector2(d.y, -d.x).normalized()
		if nr.y * outward < 0.0 or (absf(nr.y) < 0.05 and nr.x > 0.0):
			nr = -nr
		for j in sides:
			var a0 := TAU * j / sides
			var a1 := TAU * (j + 1) / sides
			var r0 := Vector3(0, sin(a0), cos(a0))
			var r1 := Vector3(0, sin(a1), cos(a1))
			var x := Vector3.RIGHT
			k.smooth_quad(at + r0 * p0.x + x * p0.y, at + r0 * p1.x + x * p1.y, at + r1 * p1.x + x * p1.y, at + r1 * p0.x + x * p0.y,
				r0 * nr.x + x * nr.y, r0 * nr.x + x * nr.y, r1 * nr.x + x * nr.y, r1 * nr.x + x * nr.y, col)
