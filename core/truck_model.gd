extends RefCounted
# The truck model: an original, unbranded, Indian-style cab-over-engine rigid truck with an open body, built from a
# few vertex-coloured meshes (see mesh_kit.gd): painted parts, glass and lamps. About four thousand triangles in
# eight draw calls. No logos and no real manufacturer's design.
#
# Truck space: forward is -z, up is +y, wheels rest on y = 0, the truck is 9 m long and 2.5 m wide.
# Caller: art.gd make_truck(), for the yard and the road scene. build() returns:
#   "root"    the node to place and turn in the world
#   "body"    chassis, cab and bed; the scene pitches and rolls it with the suspension
#   "wheels"  four hubs in the order (left front, left rear, right front, right rear); the scene spins them
#             (rotation.x) and steers the front pair (rotation.y)
#   "freight" the tarpaulin load, shown only while cargo is on board

const MeshKit = preload("res://core/mesh_kit.gd")

const PAINT := Color("d4572b")          # cab
const PAINT_DK := Color("9f3b1d")
const CREAM := Color("f2e3bd")
const BLACK := Color("23292e")
const STEEL := Color("8e979e")
const CHROME := Color("c7ced3")
const AMBER := Color("ffb42a")
const RED := Color("d6261e")
const LAMP_WHITE := Color("fff2cc")
const GLASS := Color("1c3d4a")
const GLASS_LT := Color("86adbb")
const TEAL := Color("1f6f78")           # body boards
const TEAL_DK := Color("16525a")
const WOOD_A := Color("8d5d38")
const WOOD_B := Color("7c4f2e")
const PLATE := Color("f3b82c")
const TYRE_A := Color("1a1d1f")
const TYRE_B := Color("26292c")
const TYRE_SIDE := Color("14171a")
const RIM_A := Color("aeb5ba")
const RIM_B := Color("8c949a")
const HUB := Color("3a4147")
const TARP := Color("2d5f86")
const ROPE := Color("d8cfae")

const CAB_X := 1.2
const CAB_Z0 := -4.5
const CAB_Y0 := 1.12
const TYRE_R := 0.51

static func build(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	var body := Node3D.new()
	root.add_child(body)
	var paint := MeshKit.new()
	var glass := MeshKit.new()
	var lamps := MeshKit.new()
	_chassis(paint)
	_cab(paint, glass, lamps)
	_bed(paint)
	_rear(paint, lamps)
	body.add_child(_instance(paint, MeshKit.material(0.8)))
	body.add_child(_instance(glass, _glass_material()))
	body.add_child(_instance(lamps, _lamp_material()))
	_labels(body)
	var wheels: Array = []
	for s in [-1.0, 1.0]:
		for z in [-2.6, 2.4]:
			var hub := Node3D.new()
			root.add_child(hub)
			hub.position = Vector3(s * 1.01, TYRE_R, z)
			hub.add_child(_instance(wheel_kit(s, z > 0.0), MeshKit.material(0.9)))
			wheels.append(hub)
	var freight := Node3D.new()
	body.add_child(freight)
	var tarp := MeshKit.new()
	_tarp(tarp)
	freight.add_child(_instance(tarp, MeshKit.material(0.95)))
	return {"root": root, "body": body, "wheels": wheels, "freight": freight}

static func _instance(kit: MeshKit, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = kit.to_mesh(mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func _glass_material() -> StandardMaterial3D:
	var m := MeshKit.material(0.12)
	m.metallic_specular = 0.9
	return m

static func _lamp_material() -> StandardMaterial3D:
	var m := MeshKit.material(0.5)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

# A thin flat strip from a to b, facing `out`: wipers, rope, lettering lines.
static func _line(k: MeshKit, a: Vector3, b: Vector3, width: float, out: Vector3, col: Color) -> void:
	var side := (b - a).cross(out).normalized() * (width * 0.5)
	k.quad(a + side, b + side, b - side, a - side, out, col)

# The z of the cab's front face at height y: upright below y = 2.15, raked back above it.
static func _front_z(y: float) -> float:
	if y <= 2.15:
		return CAB_Z0
	return CAB_Z0 + (y - 2.15) / (3.40 - 2.15) * 0.20

# A point on the cab front, `off` metres in front of the face.
static func _fp(x: float, y: float, off: float) -> Vector3:
	return Vector3(x, y, _front_z(y) - off)

# ---------------------------------------------------------------- chassis and running gear
static func _chassis(k: MeshKit) -> void:
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 0.45, 0.88, 0.2), Vector3(0.12, 0.28, 8.2), BLACK)                  # frame rails
		k.box(Vector3(s * 0.62, 0.72, -2.6), Vector3(0.11, 0.07, 1.0), STEEL)                 # front leaf springs
		k.box(Vector3(s * 0.62, 0.72, 2.4), Vector3(0.11, 0.09, 1.3), STEEL)                  # rear leaf springs
	for z in [-3.7, -1.9, -0.2, 1.4, 3.2]:
		k.box(Vector3(0, 0.9, z), Vector3(0.9, 0.12, 0.14), BLACK)                            # cross members
	k.cylinder(Vector3(0, TYRE_R, -2.6), 0.07, 2.0, 8, BLACK, 0)                              # front axle
	k.cylinder(Vector3(0, TYRE_R, 2.4), 0.07, 2.0, 8, BLACK, 0)                               # rear axle
	k.blob(Vector3(0, 0.5, 2.4), Vector3(0.26, 0.22, 0.26), 10, 5, Color("2c3338"))         # differential
	k.cylinder(Vector3(0, 0.62, 0.7), 0.05, 3.2, 6, BLACK, 2)                                 # propeller shaft
	k.cylinder(Vector3(0.82, 0.68, -0.3), 0.27, 1.1, 12, STEEL, 2)                            # fuel tank
	k.box(Vector3(-0.82, 0.7, -0.3), Vector3(0.36, 0.28, 0.7), BLACK)                         # battery box
	k.cylinder(Vector3(-0.62, 0.6, 1.0), 0.14, 0.9, 10, Color("6d767c"), 2)                   # silencer
	# front wheel arches, rear mudguards
	for s in [-1.0, 1.0]:
		k.arc_band(-2.6, TYRE_R, 0.56, 0.62, s * 0.84, s * 1.24, 10.0, 170.0, 10, BLACK)
		k.arc_band(2.4, TYRE_R, 0.56, 0.62, s * 0.76, s * 1.30, 8.0, 172.0, 10, BLACK)

# ---------------------------------------------------------------- cab
static func _cab(p: MeshKit, g: MeshKit, l: MeshKit) -> void:
	var prof := PackedVector2Array([Vector2(-4.50, 1.12), Vector2(-4.50, 2.15), Vector2(-4.30, 3.40), Vector2(-4.15, 3.55), Vector2(-2.40, 3.55), Vector2(-2.10, 3.38), Vector2(-2.10, 1.12)])
	p.prism_zy(prof, -CAB_X, CAB_X, PAINT)
	var zf := CAB_Z0 - 0.008
	# lower front band, grille, bumper
	p.quad(Vector3(-CAB_X, 1.12, zf), Vector3(CAB_X, 1.12, zf), Vector3(CAB_X, 1.3, zf), Vector3(-CAB_X, 1.3, zf), Vector3.FORWARD, PAINT_DK)
	p.quad(Vector3(-0.74, 1.3, zf - 0.004), Vector3(0.74, 1.3, zf - 0.004), Vector3(0.74, 2.04, zf - 0.004), Vector3(-0.74, 2.04, zf - 0.004), Vector3.FORWARD, BLACK)
	for j in 6:
		p.box(Vector3(0, 1.4 + j * 0.105, CAB_Z0 - 0.025), Vector3(1.32, 0.04, 0.03), STEEL)
	p.box(Vector3(0, 1.05, CAB_Z0 - 0.04), Vector3(2.3, 0.14, 0.1), BLACK)                    # chassis front cross member
	p.box(Vector3(0, 0.8, -4.55), Vector3(2.44, 0.34, 0.16), BLACK)                           # bumper
	p.box(Vector3(0, 0.985, -4.55), Vector3(2.4, 0.03, 0.15), CHROME)
	p.quad(Vector3(-0.27, 0.73, -4.634), Vector3(0.27, 0.73, -4.634), Vector3(0.27, 0.87, -4.634), Vector3(-0.27, 0.87, -4.634), Vector3.FORWARD, PLATE)
	for s in [-1.0, 1.0]:
		# headlamp: housing, chrome bezel, bulb; amber indicator; fog lamp on the bumper
		p.box(Vector3(s * 0.98, 1.6, CAB_Z0 - 0.05), Vector3(0.36, 0.38, 0.1), BLACK)
		p.cylinder(Vector3(s * 0.98, 1.6, -4.565), 0.155, 0.04, 14, CHROME, 2)
		l.cylinder(Vector3(s * 0.98, 1.6, -4.59), 0.118, 0.03, 14, LAMP_WHITE, 2)
		l.box(Vector3(s * 0.98, 1.34, -4.55), Vector3(0.26, 0.09, 0.03), AMBER)
		l.cylinder(Vector3(s * 0.8, 0.8, -4.635), 0.06, 0.03, 10, LAMP_WHITE, 2)
	# windscreen: rubber surround, two panes, centre pillar, wipers
	var y0 := 2.26
	var y1 := 3.3
	var nrm := Vector3(0, 0.2, -1.25)
	p.quad(_fp(-1.14, y0 - 0.04, 0.006), _fp(1.14, y0 - 0.04, 0.006), _fp(1.14, y1 + 0.04, 0.006), _fp(-1.14, y1 + 0.04, 0.006), nrm, BLACK)
	g.quad(_fp(-1.1, y0, 0.012), _fp(1.1, y0, 0.012), _fp(1.1, y1, 0.012), _fp(-1.1, y1, 0.012), nrm, GLASS)
	p.quad(_fp(-0.03, y0, 0.018), _fp(0.03, y0, 0.018), _fp(0.03, y1, 0.018), _fp(-0.03, y1, 0.018), nrm, BLACK)
	_line(p, _fp(-0.9, 2.33, 0.022), _fp(-0.25, 2.95, 0.022), 0.03, nrm, BLACK)
	_line(p, _fp(0.1, 2.33, 0.022), _fp(0.75, 2.95, 0.022), 0.03, nrm, BLACK)
	# sun visor with roof marker lamps, cream roof panel and vent
	p.box(Vector3(0, 3.44, -4.44), Vector3(2.36, 0.09, 0.34), PAINT_DK)
	for x in [-0.5, 0.0, 0.5]:
		l.box(Vector3(x, 3.44, -4.617), Vector3(0.15, 0.06, 0.04), AMBER)
	p.quad(Vector3(-1.14, 3.556, -4.12), Vector3(1.14, 3.556, -4.12), Vector3(1.14, 3.556, -2.42), Vector3(-1.14, 3.556, -2.42), Vector3.UP, CREAM)
	p.box(Vector3(0, 3.58, -3.0), Vector3(0.6, 0.05, 0.5), Color("d9c99f"))
	for s in [-1.0, 1.0]:
		var x: float = s * (CAB_X + 0.006)
		# door: dark seam, then the panel inside it; window with its frame; handle
		p.quad(Vector3(x, 1.34, -4.16), Vector3(x, 1.34, -3.02), Vector3(x, 3.32, -3.02), Vector3(x, 3.32, -4.16), Vector3(s, 0, 0), PAINT_DK)
		p.quad(Vector3(x + s * 0.003, 1.365, -4.135), Vector3(x + s * 0.003, 1.365, -3.045), Vector3(x + s * 0.003, 3.295, -3.045), Vector3(x + s * 0.003, 3.295, -4.135), Vector3(s, 0, 0), PAINT)
		p.quad(Vector3(x + s * 0.006, 2.38, -4.1), Vector3(x + s * 0.006, 2.38, -3.08), Vector3(x + s * 0.006, 3.24, -3.08), Vector3(x + s * 0.006, 3.24, -4.1), Vector3(s, 0, 0), BLACK)
		g.quad(Vector3(x + s * 0.01, 2.42, -4.07), Vector3(x + s * 0.01, 2.42, -3.11), Vector3(x + s * 0.01, 3.21, -3.11), Vector3(x + s * 0.01, 3.21, -4.07), Vector3(s, 0, 0), GLASS)
		p.box(Vector3(s * 1.222, 2.05, -3.16), Vector3(0.04, 0.045, 0.17), CHROME)
		# lower side band, marker lamp, two steps with their bracket
		p.quad(Vector3(x, 1.12, -4.5), Vector3(x, 1.12, -2.1), Vector3(x, 1.3, -2.1), Vector3(x, 1.3, -4.5), Vector3(s, 0, 0), PAINT_DK)
		l.box(Vector3(s * 1.206, 1.75, -4.38), Vector3(0.04, 0.1, 0.18), AMBER)
		p.box(Vector3(s * 1.12, 0.88, -3.62), Vector3(0.26, 0.05, 0.6), BLACK)
		p.box(Vector3(s * 1.12, 0.52, -3.62), Vector3(0.26, 0.05, 0.6), BLACK)
		p.box(Vector3(s * 1.03, 0.7, -3.62), Vector3(0.04, 0.46, 0.05), BLACK)
		# big wing mirror on two arms, with the glass facing back
		p.box(Vector3(s * 1.42, 3.12, -4.05), Vector3(0.45, 0.05, 0.05), BLACK)
		p.box(Vector3(s * 1.42, 2.46, -4.05), Vector3(0.45, 0.05, 0.05), BLACK)
		p.box(Vector3(s * 1.64, 2.78, -4.0), Vector3(0.22, 0.62, 0.07), BLACK)
		g.quad(Vector3(s * 1.54, 2.52, -3.9625), Vector3(s * 1.74, 2.52, -3.9625), Vector3(s * 1.74, 3.04, -3.9625), Vector3(s * 1.54, 3.04, -3.9625), Vector3.BACK, GLASS_LT)

# ---------------------------------------------------------------- open body: floor, boards, headboard with grille
static func _bed(k: MeshKit) -> void:
	for j in 10:
		k.box(Vector3(-1.125 + j * 0.25, 1.2, 1.25), Vector3(0.25, 0.2, 6.4), WOOD_A if j % 2 == 0 else WOOD_B)
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 1.22, 1.575, 1.325), Vector3(0.06, 0.55, 6.25), TEAL)               # side board
		k.box(Vector3(s * 1.22, 1.885, 1.325), Vector3(0.1, 0.07, 6.3), CREAM)                  # top rail
		for z in [-1.4, -0.4, 0.6, 1.6, 2.6, 3.6]:
			k.box(Vector3(s * 1.255, 1.575, z), Vector3(0.04, 0.55, 0.1), TEAL_DK)              # ribs
		for z in [-1.0, 0.1, 1.2, 2.3, 3.4]:                                                    # painted diamonds, a truck-art touch
			var x: float = s * 1.254
			k.quad(Vector3(x, 1.575, z - 0.2), Vector3(x, 1.775, z), Vector3(x, 1.575, z + 0.2), Vector3(x, 1.375, z), Vector3(s, 0, 0), Color("f2b632"))
			k.quad(Vector3(x + s * 0.002, 1.575, z - 0.1), Vector3(x + s * 0.002, 1.675, z), Vector3(x + s * 0.002, 1.575, z + 0.1), Vector3(x + s * 0.002, 1.475, z), Vector3(s, 0, 0), Color("c4352a"))
	# headboard behind the cab: solid lower panel, then a grille of bars up to a top rail
	k.box(Vector3(0, 1.8, -1.9), Vector3(2.5, 1.0, 0.08), TEAL)
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 1.18, 2.75, -1.9), Vector3(0.08, 0.95, 0.08), TEAL_DK)
	for y in [2.35, 3.2]:
		k.box(Vector3(0, y, -1.9), Vector3(2.4, 0.07, 0.07), TEAL_DK)
	for j in 7:
		k.box(Vector3(-0.9 + j * 0.3, 2.78, -1.9), Vector3(0.04, 0.83, 0.04), CREAM)
	# tail board, hinges and chrome latch rods
	k.box(Vector3(0, 1.575, 4.45), Vector3(2.5, 0.55, 0.06), TEAL)
	k.box(Vector3(0, 1.885, 4.45), Vector3(2.5, 0.07, 0.1), CREAM)
	k.quad(Vector3(-0.95, 1.42, 4.4835), Vector3(0.95, 1.42, 4.4835), Vector3(0.95, 1.73, 4.4835), Vector3(-0.95, 1.73, 4.4835), Vector3.BACK, Color("15373c"))
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 1.0, 1.575, 4.495), Vector3(0.035, 0.55, 0.03), CHROME)
		k.box(Vector3(s * 1.2, 1.35, 4.49), Vector3(0.08, 0.1, 0.04), BLACK)
		k.box(Vector3(s * 1.2, 1.8, 4.49), Vector3(0.08, 0.1, 0.04), BLACK)

# ---------------------------------------------------------------- rear lights, number plate, under-run bar, mud flaps
static func _rear(p: MeshKit, l: MeshKit) -> void:
	p.box(Vector3(0, 0.98, 4.38), Vector3(2.46, 0.22, 0.1), BLACK)                              # rear cross member
	p.quad(Vector3(-0.27, 0.9, 4.4335), Vector3(0.27, 0.9, 4.4335), Vector3(0.27, 1.06, 4.4335), Vector3(-0.27, 1.06, 4.4335), Vector3.BACK, PLATE)
	for s in [-1.0, 1.0]:
		p.box(Vector3(s * 1.1, 0.96, 4.46), Vector3(0.32, 0.32, 0.06), BLACK)
		l.box(Vector3(s * 1.1, 1.03, 4.495), Vector3(0.25, 0.13, 0.02), RED)                    # stop and tail
		l.box(Vector3(s * 1.1, 0.89, 4.495), Vector3(0.25, 0.07, 0.02), AMBER)                  # indicator
		l.box(Vector3(s * 0.8, 0.96, 4.44), Vector3(0.14, 0.09, 0.02), LAMP_WHITE)              # reverse
		p.box(Vector3(s * 1.0, 0.4, 3.1), Vector3(0.55, 0.5, 0.03), BLACK)                     # mud flap
		p.box(Vector3(s * 1.0, 0.58, 3.12), Vector3(0.55, 0.07, 0.03), AMBER)
		p.box(Vector3(s * 0.95, 0.74, 4.33), Vector3(0.06, 0.3, 0.06), BLACK)                   # under-run bar stays
	p.box(Vector3(0, 0.58, 4.4), Vector3(2.3, 0.16, 0.07), BLACK)                               # rear under-run bar
	for j in 9:
		p.box(Vector3(-1.0 + j * 0.25, 0.58, 4.4425), Vector3(0.2, 0.1, 0.02), RED if j % 2 == 0 else Color("efefe6"))

static func _label(parent: Node3D, text: String, pos: Vector3, unit: float, col: Color) -> void:
	var lb := Label3D.new()
	lb.font_size = 48
	lb.pixel_size = unit
	lb.text = text
	lb.outline_size = 0
	lb.modulate = col
	lb.shaded = false
	lb.double_sided = false
	parent.add_child(lb)
	lb.position = pos

static func _labels(body: Node3D) -> void:
	_label(body, "HORN OK PLEASE", Vector3(0, 1.575, 4.5), 0.0043, Color("fff1c1"))
	_label(body, "KA 00 0000", Vector3(0, 0.98, 4.438), 0.0017, Color("1a1a1a"))

# ---------------------------------------------------------------- tarpaulin load, roped down
static func _tarp(k: MeshKit) -> void:
	var prof := PackedVector2Array([Vector2(-1.26, 1.42), Vector2(-1.27, 2.5), Vector2(-1.1, 3.0), Vector2(-0.6, 3.14), Vector2(0.6, 3.14), Vector2(1.1, 3.0), Vector2(1.27, 2.5), Vector2(1.26, 1.42)])
	k.prism_xy(prof, -1.8, 4.4, TARP)
	var big := PackedVector2Array()
	for pt in prof:
		big.append(Vector2(pt.x * 1.012, (pt.y - 2.28) * 1.012 + 2.28))
	for z in [-1.0, 0.1, 1.2, 2.3, 3.4]:
		k.prism_xy(big, z - 0.04, z + 0.04, ROPE)
	_line(k, Vector3(-1.1, 1.6, 4.405), Vector3(1.1, 3.0, 4.405), 0.05, Vector3.BACK, ROPE)
	_line(k, Vector3(1.1, 1.6, 4.405), Vector3(-1.1, 3.0, 4.405), 0.05, Vector3.BACK, ROPE)

# ---------------------------------------------------------------- wheels
# One hub's mesh. `outward` is +1 for a right-hand wheel and -1 for a left-hand wheel; rear hubs carry a twin tyre.
# The tread alternates two shades so the spin can be seen.
static func wheel_kit(outward: float, dual: bool) -> MeshKit:
	var k := MeshKit.new()
	if dual:
		_tyre(k, -0.135, 0.25, outward, false)
		_tyre(k, 0.135, 0.25, outward, true)
	else:
		_tyre(k, 0.0, 0.3, outward, true)
	return k

static func _tyre(k: MeshKit, cx: float, width: float, outward: float, face: bool) -> void:
	var sides := 20
	var hw := width * 0.5
	var xo := cx + outward * hw
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var c0 := Vector2(cos(a0), sin(a0))                    # (z, y) on the rim of the wheel
		var c1 := Vector2(cos(a1), sin(a1))
		var tread := TYRE_A if i % 2 == 0 else TYRE_B
		k.quad(Vector3(cx - hw, c0.y * TYRE_R, c0.x * TYRE_R), Vector3(cx + hw, c0.y * TYRE_R, c0.x * TYRE_R), Vector3(cx + hw, c1.y * TYRE_R, c1.x * TYRE_R), Vector3(cx - hw, c1.y * TYRE_R, c1.x * TYRE_R), Vector3(0, c0.y + c1.y, c0.x + c1.x), tread)
		for sd in [-1.0, 1.0]:
			var x: float = cx + sd * hw
			var ro := TYRE_R * 0.96
			k.quad(Vector3(x, c0.y * 0.31, c0.x * 0.31), Vector3(x, c0.y * ro, c0.x * ro), Vector3(x, c1.y * ro, c1.x * ro), Vector3(x, c1.y * 0.31, c1.x * 0.31), Vector3(sd, 0, 0), TYRE_SIDE)
		if face:
			var xf := xo + outward * 0.006
			var rim := RIM_A if i % 2 == 0 else RIM_B
			k.quad(Vector3(xf, c0.y * 0.13, c0.x * 0.13), Vector3(xf, c0.y * 0.31, c0.x * 0.31), Vector3(xf, c1.y * 0.31, c1.x * 0.31), Vector3(xf, c1.y * 0.13, c1.x * 0.13), Vector3(outward, 0, 0), rim)
			k.tri(Vector3(xf + outward * 0.012, 0, 0), Vector3(xf + outward * 0.012, c0.y * 0.13, c0.x * 0.13), Vector3(xf + outward * 0.012, c1.y * 0.13, c1.x * 0.13), Vector3(outward, 0, 0), HUB)
			if i % 2 == 0:
				var a := (a0 + a1) * 0.5
				k.box(Vector3(xf + outward * 0.012, sin(a) * 0.2, cos(a) * 0.2), Vector3(0.03, 0.035, 0.035), CHROME)
