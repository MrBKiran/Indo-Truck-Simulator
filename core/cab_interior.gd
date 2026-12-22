extends RefCounted
# The inside of the cab seen from the driver's seat (right-hand drive): headliner with a fringe, sun visor, the right-hand
# pillar and door, two outside mirrors, a padded dashboard with vents, radio and switches, an instrument cluster, a GPS unit,
# wipers, and a leather-covered steering wheel that turns. All original geometry.
#
# Everything is a child of the cab-view camera ("camera space": the eye is the origin, -z is forward, +x is right, +y is up),
# so it rides with the driver's head. The gauges (cab_hud.gd) and the GPS (core/gps_card.gd) are drawn into one small
# off-screen picture, a few times a second, and shown on the cluster and the GPS screen. The camera uses a 65 degree
# vertical field of view. Light comes from shaders/cab.gdshader.
#
# Callers: yard.gd and road.gd. _ready() calls build(cam); refresh() shows or hides result["root"], calls set_wheel(),
# tick() and set_wipers(). core/mirrors.gd fills the two mirrors.

const MeshKit = preload("res://core/mesh_kit.gd")
const Look = preload("res://core/look.gd")
const CabHud = preload("res://cab_hud.gd")
const GpsCard = preload("res://core/gps_card.gd")

const WHEEL_TURN_DEG := 150.0              # what a full-lock steering input turns the drawn wheel by
const WHEEL_CENTRE := Vector3(0.0, -0.475, -0.52)
const WHEEL_RADIUS := 0.232
const WHEEL_TILT_DEG := 42.0               # the wheel plane leans 42 degrees from horizontal
const PICTURE := Vector2i(1024, 640)       # gauges on top (1024 x 308), GPS below (480 x 304)
const PICTURE_EVERY := 3                   # frames between redraws of the gauges
const HOOD_D := 0.76                       # the front lip of the instrument hood, metres ahead of the eye

const PLASTIC := Color("3d3a36")
const PLASTIC_DARK := Color("24221f")
const PLASTIC_LIGHT := Color("6b645a")
const HEADLINER := Color("a39a86")
const BLACK := Color("151413")
const VELVET := Color("6e1620")
const GOLD := Color("d9a441")
const CHROME := Color("d5d8da")

# The dashboard's side view as (distance ahead, height): glass edge, flat top, the slope with the controls, the padded nose.
const DASH := [Vector2(1.34, -0.375), Vector2(1.18, -0.352), Vector2(1.02, -0.345), Vector2(0.97, -0.350), Vector2(0.74, -0.428), Vector2(0.705, -0.448), Vector2(0.69, -0.485), Vector2(0.70, -0.60), Vector2(0.80, -0.85)]

static func _mat() -> ShaderMaterial:
	return Look.shader_material("cab", "cab", {"leather": "leather", "noise_tex": "noise"})

static func build(cam: Camera3D) -> Dictionary:
	var root := Node3D.new()
	cam.add_child(root)
	var k := MeshKit.new()
	_shell(k)
	_dash(k)
	_hood(k)
	_charms(k)
	var body := _add(root, k.to_mesh(_mat()))
	body.name = "Cab"
	var vp := SubViewport.new()
	vp.size = PICTURE
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	root.add_child(vp)
	var panel := CabHud.new()
	panel.layer = "cluster"
	vp.add_child(panel)
	var gps := GpsCard.new()
	vp.add_child(gps)
	gps.position = Vector2(0, 320)
	gps.size = Vector2(480, 304)
	_screen(root, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.318, -0.80)), Vector2(0.60, 0.18), vp, Rect2(0, 0, 1024, 308), 0.40)
	var unit := Transform3D(Basis(Vector3.UP, 0.42) * Basis(Vector3.RIGHT, -0.16), Vector3(-0.53, -0.262, -0.82))
	var g := MeshKit.new()
	g.bevel_box(Vector3(0, 0, -0.018), Vector3(0.315, 0.215, 0.03), 0.012, BLACK)
	g.tube(PackedVector3Array([Vector3(0, -0.09, -0.03), Vector3(0, -0.17, -0.05)]), 0.014, 8, BLACK)
	_add(root, g.to_mesh(_mat())).transform = unit
	_screen(root, unit, Vector2(0.285, 0.1805), vp, Rect2(0, 320, 480, 304), 0.55)
	var wipers: Array = []
	for w: Array in [[-1.02, 0.0], [0.02, 0.0]]:
		wipers.append(_wiper(root, float(w[0])))
	var mirrors := [_mirror(root, Vector3(0.985, 0.03, -0.98), Vector2(0.19, 0.40), true), _mirror(root, Vector3(-1.23, 0.06, -1.30), Vector2(0.23, 0.46), false)]
	var wheel := _wheel(root)
	root.visible = false
	return {"root": root, "wheel": wheel, "panel": panel, "gps": gps, "picture": vp, "wipers": wipers, "mirrors": mirrors, "count": 0}

# Turns the drawn wheel. `turn` is -1 (full left) to +1 (full right); right is clockwise as the driver sees it.
static func set_wheel(wheel: Node3D, turn: float) -> void:
	wheel.get_child(0).rotation.z = -turn * deg_to_rad(WHEEL_TURN_DEG)

# Call once a frame while the cab is showing: refreshes the picture of the gauges now and then.
static func tick(cab: Dictionary) -> void:
	cab["count"] = int(cab["count"]) + 1
	if int(cab["count"]) % PICTURE_EVERY == 0:
		(cab["picture"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE

# phase 0 is parked; it goes round and round while it rains.
static func set_wipers(cab: Dictionary, phase: float) -> void:
	var a := (0.5 - 0.5 * cos(phase * TAU)) * 1.45
	for w: Node3D in cab["wipers"]:
		w.rotation.z = a

static func _add(root: Node3D, mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi

# A flat rectangle facing the driver (+z of `at`) that shows one piece of a viewport's picture.
static func _screen(root: Node3D, at: Transform3D, size: Vector2, vp: SubViewport, piece: Rect2, glow: float) -> void:
	var q := QuadMesh.new()
	q.size = size
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/screen.gdshader")
	m.set_shader_parameter("picture", vp.get_texture())
	m.set_shader_parameter("part", Vector4(piece.position.x / PICTURE.x, piece.position.y / PICTURE.y, piece.size.x / PICTURE.x, piece.size.y / PICTURE.y))
	m.set_shader_parameter("self_lit", glow)
	q.material = m
	_add(root, q).transform = at

# ---------------------------------------------------------------- shape helpers
# Runs a smooth side view (distance ahead, height) across x0..x1.
static func _sweep(k: MeshKit, side: Array, x0: float, x1: float, col: Color) -> void:
	var normals: Array = []
	for j in side.size():
		var a: Vector2 = side[maxi(j - 1, 0)]
		var b: Vector2 = side[mini(j + 1, side.size() - 1)]
		var t := (b - a).normalized()
		normals.append(Vector3(0.0, -t.x, -t.y))                      # up and towards the driver
	for j in side.size() - 1:
		var p: Vector2 = side[j]
		var q: Vector2 = side[j + 1]
		k.smooth_quad(Vector3(x0, p.y, -p.x), Vector3(x1, p.y, -p.x), Vector3(x1, q.y, -q.x), Vector3(x0, q.y, -q.x), normals[j], normals[j], normals[j + 1], normals[j + 1], col)

# Moves everything added since `from` into place.
static func _place(k: MeshKit, from: int, at: Transform3D) -> void:
	for j in range(from, k.v.size()):
		k.v[j] = at * k.v[j]
		k.n[j] = (at.basis * k.n[j]).normalized()

# A frame lying on the control slope: x across, y up the slope, z out of it. `u` is 0 at the top edge, 1 at the bottom.
static func _slope(x: float, u: float) -> Transform3D:
	var a := Vector3(0, DASH[3].y, -DASH[3].x)
	var b := Vector3(0, DASH[4].y, -DASH[4].x)
	var up := (a - b).normalized()
	return Transform3D(Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up)), Vector3(x, 0, 0) + a.lerp(b, u))

# ---------------------------------------------------------------- roof, pillar, door
static func _shell(k: MeshKit) -> void:
	k.kind = MeshKit.M_PLASTER
	k.quad(Vector3(-2.2, 0.60, 0.3), Vector3(0.74, 0.60, 0.3), Vector3(0.74, 0.545, -0.90), Vector3(-2.2, 0.545, -0.90), Vector3(0, -1, 0.1), HEADLINER)
	k.quad(Vector3(-2.2, 0.545, -0.90), Vector3(0.74, 0.545, -0.90), Vector3(0.74, 0.475, -1.00), Vector3(-2.2, 0.475, -1.00), Vector3(0, -0.7, 0.7), HEADLINER.darkened(0.25))
	k.kind = MeshKit.M_PLAIN
	k.bevel_box(Vector3(0.0, 0.515, -0.86), Vector3(0.62, 0.15, 0.022), 0.01, Color("8c8370"))                 # the driver's sun visor
	k.tube(PackedVector3Array([Vector3(-0.33, 0.575, -0.86), Vector3(0.33, 0.575, -0.86)]), 0.007, 6, CHROME)
	k.bevel_box(Vector3(-1.15, 0.515, -0.88), Vector3(0.70, 0.13, 0.022), 0.01, Color("8c8370"))
	var rings: Array = []                                                                                      # the right-hand pillar, raked back
	for j in 6:
		var t := j / 5.0
		var c := Vector3(lerpf(0.735, 0.655, t), lerpf(-0.46, 0.60, t), lerpf(-1.24, -0.93, t))
		var r := lerpf(0.075, 0.056, t)
		var ring: Array = []
		for i in 10:
			var a := TAU * i / 10.0
			ring.append(c + Vector3(cos(a) * r, 0.0, sin(a) * r * 1.25))
		rings.append(ring)
	k.loft(rings, PLASTIC_LIGHT)
	k.tube(PackedVector3Array([Vector3(0.645, -0.05, -1.03), Vector3(0.605, -0.03, -0.99), Vector3(0.575, 0.22, -0.91), Vector3(0.605, 0.25, -0.93)]), 0.013, 8, BLACK)   # grab handle
	var sill: Array = [Vector2(0.60, -0.90), Vector2(0.60, -0.47), Vector2(0.612, -0.40), Vector2(0.64, -0.365), Vector2(0.69, -0.352), Vector2(0.76, -0.356)]
	var nn: Array = [Vector3(-1, 0, 0), Vector3(-1, 0.05, 0), Vector3(-0.9, 0.4, 0), Vector3(-0.5, 0.85, 0), Vector3(-0.1, 1, 0), Vector3(0, 1, 0)]
	for j in sill.size() - 1:
		var a: Vector2 = sill[j]
		var b: Vector2 = sill[j + 1]
		k.smooth_quad(Vector3(a.x, a.y, -1.22), Vector3(a.x, a.y, 0.4), Vector3(b.x, b.y, 0.4), Vector3(b.x, b.y, -1.22), nn[j], nn[j], nn[j + 1], nn[j + 1], PLASTIC if j != 3 else PLASTIC_LIGHT)
	k.kind = MeshKit.M_RUBBER
	k.bevel_box(Vector3(0.725, -0.349, -0.45), Vector3(0.022, 0.02, 1.5), 0.006, BLACK)                          # the window's rubber seal
	k.kind = MeshKit.M_PLAIN
	k.bevel_box(Vector3(0.735, 0.60, -0.35), Vector3(0.09, 0.26, 1.42), 0.03, PLASTIC_LIGHT)                       # rail over the door
	k.kind = MeshKit.M_RUBBER
	k.bevel_box(Vector3(-0.75, 0.470, -1.005), Vector3(2.95, 0.022, 0.02), 0.006, BLACK)                         # windscreen seals
	k.bevel_box(Vector3(-0.75, -0.372, -1.325), Vector3(2.95, 0.022, 0.02), 0.006, BLACK)
	for r: Array in [[Vector3(0.74, -0.31, -1.22), Vector3(1.00, -0.19, -1.02)], [Vector3(0.70, 0.36, -1.04), Vector3(1.00, 0.245, -1.02)], [Vector3(-1.60, 0.36, -1.32), Vector3(-1.25, 0.24, -1.32)], [Vector3(-1.60, -0.30, -1.36), Vector3(-1.25, -0.12, -1.32)]]:
		k.tube(PackedVector3Array([r[0], r[1]]), 0.012, 6, BLACK)                                               # mirror arms

# ---------------------------------------------------------------- dashboard
static func _dash(k: MeshKit) -> void:
	k.kind = MeshKit.M_PLAIN
	_sweep(k, DASH, -2.3, 0.70, PLASTIC)
	k.kind = MeshKit.M_PLASTER                                                                                  # the velvet runner with a gold edge
	_sweep(k, [Vector2(1.17, -0.348), Vector2(1.06, -0.3425), Vector2(1.01, -0.341), Vector2(0.985, -0.3445)], -2.2, -0.36, VELVET)
	k.kind = MeshKit.M_PLAIN
	_sweep(k, [Vector2(0.986, -0.3440), Vector2(0.972, -0.3462)], -2.2, -0.36, GOLD)
	for j in 46:
		var x := -2.18 + 0.04 * j
		k.tri(Vector3(x - 0.013, -0.3462, -0.9715), Vector3(x + 0.013, -0.3462, -0.9715), Vector3(x, -0.3555, -0.945), Vector3(0, 0.8, 0.6), GOLD)
	for x: float in [-1.32, -1.08]:                                                                              # round air vents
		_vent(k, x, 0.36)
	_vent(k, 0.52, 0.34)
	var at := k.v.size()                                                                                       # radio
	k.bevel_box(Vector3(0, 0, 0.006), Vector3(0.30, 0.105, 0.02), 0.006, BLACK)
	k.kind = MeshKit.M_LAMP
	k.quad(Vector3(-0.075, -0.004, 0.0165), Vector3(0.075, -0.004, 0.0165), Vector3(0.075, 0.034, 0.0165), Vector3(-0.075, 0.034, 0.0165), Vector3.BACK, Color("2e6f5a"))
	k.kind = MeshKit.M_CHROME
	for x: float in [-0.115, 0.115]:
		k.lathe(Vector3(x, 0.008, 0.016), PackedVector2Array([Vector2(0.021, 0.0), Vector2(0.019, 0.016), Vector2(0.015, 0.019), Vector2(0.0, 0.019)]), 16, CHROME, 2)
	k.kind = MeshKit.M_PLAIN
	for j in 6:
		k.bevel_box(Vector3(-0.0625 + 0.025 * j, -0.030, 0.018), Vector3(0.02, 0.014, 0.008), 0.003, PLASTIC_LIGHT)
	_place(k, at, _slope(-0.79, 0.52))
	for j in 7:                                                                                                # rocker switches
		at = k.v.size()
		var red := j == 6
		k.bevel_box(Vector3.ZERO, Vector3(0.031, 0.046, 0.018), 0.004, Color("a02a20") if red else BLACK)
		k.kind = MeshKit.M_LAMP
		k.quad(Vector3(-0.008, 0.010, 0.0095), Vector3(0.008, 0.010, 0.0095), Vector3(0.008, 0.015, 0.0095), Vector3(-0.008, 0.015, 0.0095), Vector3.BACK, Color("ffd9a0") if not red else Color("ff8a70"))
		k.kind = MeshKit.M_PLAIN
		_place(k, at, _slope(0.375 + 0.0365 * j if j < 3 else -0.62 + 0.0365 * (j - 3) + 0.0, 0.80 if j < 3 else 0.86))
	at = k.v.size()                                                                                            # the glove box lid
	k.bevel_box(Vector3.ZERO, Vector3(0.62, 0.16, 0.012), 0.005, PLASTIC.lightened(0.06))
	k.bevel_box(Vector3(0, -0.05, 0.010), Vector3(0.10, 0.02, 0.012), 0.004, BLACK)
	_place(k, at, _slope(-1.72, 0.52))
	k.lathe(Vector3(0.0, -0.44, -0.66), PackedVector2Array([Vector2(0.055, -0.06), Vector2(0.062, 0.0), Vector2(0.050, 0.05)]), 14, PLASTIC_DARK, 2)   # steering column
	for s: float in [-1.0, 1.0]:                                                                                 # indicator and wiper stalks
		k.tube(PackedVector3Array([Vector3(s * 0.05, -0.415, -0.665), Vector3(s * 0.20, -0.382, -0.675)]), 0.008, 8, BLACK)
		k.lathe(Vector3(s * 0.225, -0.377, -0.677), PackedVector2Array([Vector2(0.0, -0.028), Vector2(0.012, -0.026), Vector2(0.014, 0.02), Vector2(0.0, 0.026)]), 8, BLACK, 0)

static func _vent(k: MeshKit, x: float, u: float) -> void:
	var at := k.v.size()
	k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.062, 0.0), Vector2(0.060, 0.012), Vector2(0.052, 0.014), Vector2(0.048, 0.004)]), 20, PLASTIC_DARK, 2)
	k.cylinder(Vector3(0, 0, -0.004), 0.05, 0.004, 20, Color("0b0b0a"), 2)
	for j in 5:
		var y := -0.034 + 0.017 * j
		k.bevel_box(Vector3(0, y, 0.005), Vector3(2.0 * sqrt(0.0024 - y * y), 0.005, 0.010), 0.002, PLASTIC_LIGHT.darkened(0.3))
	_place(k, at, _slope(x, u))

# The hood over the instruments: a rounded shell that is deepest at the dials and dies away towards the glass.
static func _hood(k: MeshKit) -> void:
	k.kind = MeshKit.M_PLAIN
	var rings: Array = []
	for r: Array in [[HOOD_D + 0.05, 0.312, 0.186, -0.408], [HOOD_D, 0.316, 0.190, -0.410], [HOOD_D - 0.006, 0.324, 0.200, -0.412], [HOOD_D, 0.332, 0.208, -0.414], [HOOD_D + 0.10, 0.334, 0.196, -0.41], [HOOD_D + 0.24, 0.318, 0.130, -0.40], [HOOD_D + 0.36, 0.29, 0.03, -0.37]]:
		var ring: Array = []
		for j in 25:
			var a := PI * j / 24.0
			var cx := signf(cos(a)) * pow(absf(cos(a)), 0.45)
			ring.append(Vector3(cx * float(r[1]), float(r[3]) + pow(sin(a), 0.42) * float(r[2]), -float(r[0])))
		rings.append(ring)
	k.loft([rings[3], rings[4], rings[5], rings[6]], PLASTIC_DARK, true)
	for j in 24:                                                                                               # the lip and the inside, facing the driver
		for q in 3:
			var out := Vector3(0, 0, 1) if q == 1 else (Vector3(0, 0.3, 0.9) if q == 2 else Vector3(-signf(rings[0][j].x) * 0.4, -0.5, 0.6))
			k.quad(rings[q][j], rings[q][j + 1], rings[q + 1][j + 1], rings[q + 1][j], out, PLASTIC_DARK)
	k.kind = MeshKit.M_RUBBER
	var back := PackedVector3Array()
	for q: Vector3 in rings[0]:
		back.append(Vector3(q.x, q.y, -HOOD_D - 0.0495))
	k.panel(back, Vector3.BACK, Color("0c0c0c"))

# ---------------------------------------------------------------- fringe, tassels, lemon and chillies
static func _charms(k: MeshKit) -> void:
	k.kind = MeshKit.M_PLASTER
	k.quad(Vector3(-2.1, 0.468, -0.995), Vector3(0.62, 0.468, -0.995), Vector3(0.62, 0.440, -0.992), Vector3(-2.1, 0.440, -0.992), Vector3.BACK, VELVET)
	var colours := [Color("c98f2d"), Color("8f1f27"), Color("2f6b45")]
	for j in 68:
		var x := -2.08 + 0.04 * j
		var col: Color = colours[j % 3]
		k.tri(Vector3(x - 0.017, 0.441, -0.990), Vector3(x + 0.017, 0.441, -0.990), Vector3(x, 0.402 + 0.006 * sin(j * 2.1), -0.990), Vector3.BACK, col)
	for x: float in [-0.60, -0.54]:                                                                              # two silk tassels
		k.tube(PackedVector3Array([Vector3(x, 0.44, -0.97), Vector3(x, 0.36, -0.97)]), 0.002, 4, GOLD)
		k.lathe(Vector3(x, 0.30, -0.97), PackedVector2Array([Vector2(0.018, -0.075), Vector2(0.013, 0.0), Vector2(0.008, 0.03), Vector2(0.012, 0.045), Vector2(0.0, 0.06)]), 10, Color("9c1f28") if x < -0.57 else Color("c98f2d"), 1)
	k.tube(PackedVector3Array([Vector3(-0.98, 0.44, -0.97), Vector3(-0.98, 0.20, -0.97)]), 0.0015, 4, Color("d8cfae"))
	k.kind = MeshKit.M_PLAIN
	k.lathe(Vector3(-0.98, 0.29, -0.97), PackedVector2Array([Vector2(0.0, -0.030), Vector2(0.016, -0.022), Vector2(0.022, 0.0), Vector2(0.016, 0.020), Vector2(0.0, 0.029)]), 12, Color("c9b11f"), 1)
	for j in 6:
		var a := TAU * j / 6.0
		var foot := Vector3(-0.98 + cos(a) * 0.026, 0.165 + 0.012 * (j % 3), -0.97 + sin(a) * 0.012)
		k.tube(PackedVector3Array([Vector3(-0.98, 0.245 - 0.012 * (j % 2), -0.97), foot]), 0.0042, 5, Color("3a6d22"))

# ---------------------------------------------------------------- mirrors and wipers
static func _mirror(root: Node3D, at: Vector3, size: Vector2, right: bool) -> Dictionary:
	var holder := Node3D.new()
	root.add_child(holder)
	holder.position = at
	holder.basis = Basis.looking_at(at.normalized(), Vector3.UP) * Basis(Vector3.UP, 0.10 if right else -0.10)
	var k := MeshKit.new()
	k.kind = MeshKit.M_PLAIN
	k.bevel_box(Vector3(0, 0, -0.030), Vector3(size.x + 0.030, size.y + 0.030, 0.058), 0.022, BLACK)
	k.bevel_box(Vector3(0, -size.y * 0.5 - 0.11, -0.030), Vector3(size.x + 0.02, 0.16, 0.055), 0.022, BLACK)
	_add(holder, k.to_mesh(_mat()))
	var mats: Array = []
	for part: Array in [[Vector3(0, 0, 0.001), size, Vector4(0, 0, 1, 1)], [Vector3(0, -size.y * 0.5 - 0.11, 0.001), Vector2(size.x - 0.01, 0.13), Vector4(0.0, 0.32, 1.0, 0.55)]]:
		var q := QuadMesh.new()
		q.size = part[1]
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/screen.gdshader")
		m.set_shader_parameter("mirror", true)
		m.set_shader_parameter("live", 0.0)
		m.set_shader_parameter("part", part[2])
		q.material = m
		_add(holder, q).position = part[0]
		mats.append(m)
	return {"mats": mats, "aspect": size.x / size.y, "right": right}

static func _wiper(root: Node3D, x: float) -> Node3D:
	var pivot := Node3D.new()
	root.add_child(pivot)
	pivot.position = Vector3(x, -0.352, -1.335)
	pivot.rotation.x = 0.36                                                                                    # lies on the raked glass
	var spin := Node3D.new()
	pivot.add_child(spin)
	var k := MeshKit.new()
	k.kind = MeshKit.M_RUBBER
	k.tube(PackedVector3Array([Vector3(0, 0, 0.012), Vector3(-0.40, 0.012, 0.012)]), 0.006, 6, BLACK)
	k.box(Vector3(-0.44, 0.012, 0.004), Vector3(0.62, 0.012, 0.010), BLACK)
	_add(spin, k.to_mesh(_mat()))
	return spin

# ---------------------------------------------------------------- steering wheel
static func _wheel(root: Node3D) -> Node3D:
	var base := Node3D.new()
	root.add_child(base)
	base.position = WHEEL_CENTRE
	var tilt := deg_to_rad(WHEEL_TILT_DEG)
	# the wheel plane: u across, v up the face (away and up), n towards the driver
	base.basis = Basis(Vector3.RIGHT, Vector3(0, sin(tilt), -cos(tilt)), Vector3(0, cos(tilt), sin(tilt)))
	var spin := Node3D.new()
	base.add_child(spin)
	var k := MeshKit.new()
	k.kind = MeshKit.M_PLANKS                                                                                   # leather in the cab shader
	var segs := 48
	var sides := 10
	for i in segs:
		var t0 := TAU * i / segs
		var t1 := TAU * (i + 1) / segs
		var col := Color("2a2422") if i % 12 != 0 else Color("7c1c20")                                            # leather with four stitched red bands
		for s in sides:
			var f0 := TAU * s / sides
			var f1 := TAU * (s + 1) / sides
			k.smooth_quad(_ring(t0, f0), _ring(t0, f1), _ring(t1, f1), _ring(t1, f0), _out(t0, f0), _out(t0, f1), _out(t1, f1), _out(t1, f0), col)
	k.kind = MeshKit.M_PLAIN
	for ang: float in [PI * 0.97, PI * 0.03, -PI * 0.5]:                                                          # three spokes: left, right and down
		var d := Vector3(cos(ang), sin(ang), 0.0)
		var w := Vector3(-d.y, d.x, 0.0)
		var rings: Array = []
		for r: Array in [[0.05, 0.034, 0.013], [0.12, 0.022, 0.010], [WHEEL_RADIUS - 0.006, 0.017, 0.009]]:
			var ring: Array = []
			for j in 8:
				var a := TAU * j / 8.0
				ring.append(d * float(r[0]) + w * cos(a) * float(r[1]) + Vector3(0, 0, sin(a) * float(r[2]) - (0.02 if float(r[0]) < 0.1 else 0.008)))
			rings.append(ring)
		k.loft(rings, PLASTIC_DARK)
	k.lathe(Vector3(0, 0, -0.02), PackedVector2Array([Vector2(0.070, -0.03), Vector2(0.074, 0.0), Vector2(0.068, 0.020), Vector2(0.050, 0.030), Vector2(0.0, 0.034)]), 24, PLASTIC_DARK, 2)
	k.kind = MeshKit.M_CHROME
	k.lathe(Vector3(0, 0, 0.0125), PackedVector2Array([Vector2(0.030, 0.0), Vector2(0.028, 0.004), Vector2(0.0, 0.005)]), 18, GOLD, 2)
	_add(spin, k.to_mesh(_mat()))
	return base

# A point on the wheel rim tube: t is the angle round the wheel, f the angle round the tube.
static func _ring(t: float, f: float) -> Vector3:
	return Vector3(cos(t), sin(t), 0.0) * WHEEL_RADIUS + _out(t, f) * 0.0165

static func _out(t: float, f: float) -> Vector3:
	return Vector3(cos(t), sin(t), 0.0) * cos(f) + Vector3(0, 0, sin(f))
