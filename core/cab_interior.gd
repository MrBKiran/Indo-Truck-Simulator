extends RefCounted
# The inside of the cab seen from the driver's seat (right-hand drive): headliner and sun visors, the two pillars,
# wing mirrors, a dashboard with vents, switches and a radio, an instrument hood with a recessed face, a 3D steering
# wheel that turns, wipers at rest, and a few hanging charms. All original, low-polygon geometry.
#
# Everything is a child of the cab-view camera ("camera space": the eye is the origin, -z is forward, +x is right,
# +y is up), so it rides with the driver's head and the pillars never drift from the glass. The gauges are still drawn
# by cab_hud.gd as a 2D overlay; the recessed instrument face made here sits exactly behind them (see FACE).
# Screen coordinates below are the 1280 x 720 design space. The camera must use a 65 degree vertical field of view
# at 16:9 for them to line up; both scenes set that for the cab view.
#
# Callers: yard.gd and road.gd. _ready() calls build(cam); refresh() shows or hides result["root"] and calls
# set_wheel(result["wheel"], turn) with the steering as -1 (full left) to +1 (full right).

const MeshKit = preload("res://core/mesh_kit.gd")

const TAN_HALF := 0.63707                  # tan(32.5 degrees): half of a 65 degree vertical field of view
const ASPECT := 16.0 / 9.0
const WHEEL_TURN_DEG := 150.0              # what a full-lock steering input turns the drawn wheel by
const WHEEL_CENTRE := Vector3(0.0, -0.44, -0.55)
const WHEEL_RADIUS := 0.22
const WHEEL_TILT_DEG := 30.0               # the wheel plane leans 30 degrees from horizontal, like a truck's
const DASH_A := -0.5263                    # dash top: y = DASH_A + DASH_B * d, d being the distance ahead of the eye
const DASH_B := 0.213
const FACE := Rect2(366, 464, 552, 130)    # the instrument face in screen pixels; cab_hud.gd draws its dials on it
const LIGHT := Vector3(0.3, -0.75, -0.55)  # the baked light, in camera space

const HEADLINER := Color("4b4a44")
const HEADLINER_EDGE := Color("302f2b")
const PILLAR := Color("20282e")
const PILLAR_TRIM := Color("3d4953")
const DASH := Color("2c343a")
const DASH_EDGE := Color("48555e")
const DARK := Color("0b1115")
const BLACK := Color("14191d")
const SWITCH := Color("565f66")

static func S(px: float, py: float, d: float) -> Vector3:
	return Vector3((px / 640.0 - 1.0) * TAN_HALF * ASPECT * d, (1.0 - py / 360.0) * TAN_HALF * d, -d)

static func _on(x: float, d: float, lift := 0.0) -> Vector3:
	return Vector3(x, DASH_A + DASH_B * d + lift, -d)

# A rectangle given in screen pixels, `d` metres ahead of the eye, facing the driver.
static func _sq(k: MeshKit, x0: float, y0: float, x1: float, y1: float, d: float, col: Color) -> void:
	k.quad(S(x0, y1, d), S(x1, y1, d), S(x1, y0, d), S(x0, y0, d), Vector3.BACK, col)

static func _sp(k: MeshKit, pts: Array, d: float, col: Color) -> void:
	var arr := PackedVector3Array()
	for p in pts:
		arr.append(S(p.x, p.y, d))
	k.panel(arr, Vector3.BACK, col)

static func build(cam: Camera3D) -> Dictionary:
	var root := Node3D.new()
	cam.add_child(root)
	var k := MeshKit.new()
	_shell(k)
	_mirrors(k)
	_dash(k)
	_charms(k)
	k.bake_light(LIGHT)
	var flat := MeshKit.material(1.0)
	flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MeshInstance3D.new()
	mi.mesh = k.to_mesh(flat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var wheel := _wheel(root)
	root.visible = false
	return {"root": root, "wheel": wheel}

# Turns the drawn wheel. `turn` is -1 (full left) to +1 (full right); right is clockwise as the driver sees it.
static func set_wheel(wheel: Node3D, turn: float) -> void:
	wheel.get_child(0).rotation.z = -turn * deg_to_rad(WHEEL_TURN_DEG)

# ---------------------------------------------------------------- headliner, pillars
static func _shell(k: MeshKit) -> void:
	_sq(k, 0, 0, 1280, 56, 0.95, HEADLINER)
	_sq(k, 0, 56, 1280, 64, 0.93, HEADLINER_EDGE)
	# sun visors folded up against the headliner
	for x0 in [300.0, 770.0]:
		_sq(k, x0, 4, x0 + 250, 50, 0.9, Color("6d6c62"))
		_sq(k, x0 + 6, 9, x0 + 244, 45, 0.89, Color("5f5e55"))
	# the driver's pillar (right) is nearer and thicker than the passenger's
	_sp(k, [Vector2(1112, 0), Vector2(1280, 0), Vector2(1280, 560), Vector2(1196, 560)], 0.88, PILLAR)
	_sp(k, [Vector2(1102, 0), Vector2(1114, 0), Vector2(1198, 560), Vector2(1188, 560)], 0.87, PILLAR_TRIM)
	_sp(k, [Vector2(0, 0), Vector2(78, 0), Vector2(38, 560), Vector2(0, 560)], 0.88, PILLAR)
	_sp(k, [Vector2(78, 0), Vector2(88, 0), Vector2(48, 560), Vector2(38, 560)], 0.87, PILLAR_TRIM)
	# door tops with an arm rest at each lower corner
	_sp(k, [Vector2(1196, 560), Vector2(1280, 560), Vector2(1280, 720), Vector2(1206, 720)], 0.8, Color("1a2228"))
	_sp(k, [Vector2(1204, 600), Vector2(1280, 600), Vector2(1280, 640), Vector2(1208, 640)], 0.78, Color("2d3a43"))
	_sp(k, [Vector2(0, 560), Vector2(40, 560), Vector2(64, 720), Vector2(0, 720)], 0.8, Color("1a2228"))
	_sp(k, [Vector2(0, 600), Vector2(46, 600), Vector2(56, 640), Vector2(0, 640)], 0.78, Color("2d3a43"))

# ---------------------------------------------------------------- wing mirrors with a painted-on view behind
static func _mirrors(k: MeshKit) -> void:
	for mx in [84.0, 1136.0]:
		var left: bool = mx < 640.0
		# the arm back to the pillar, then the housing
		if left:
			_sp(k, [Vector2(76, 296), Vector2(92, 296), Vector2(50, 336), Vector2(30, 336)], 0.87, BLACK)
		else:
			_sp(k, [Vector2(1196, 296), Vector2(1212, 296), Vector2(1280, 340), Vector2(1280, 352)], 0.87, BLACK)
		_sq(k, mx, 196, mx + 66, 364, 0.86, BLACK)
		_sq(k, mx + 5, 201, mx + 61, 235, 0.855, Color("a9cfdc"))        # sky
		_sq(k, mx + 5, 235, mx + 61, 262, 0.855, Color("8fb6c4"))        # haze
		_sq(k, mx + 5, 262, mx + 61, 310, 0.855, Color("5d6368"))        # road
		_sq(k, mx + 5, 310, mx + 61, 359, 0.855, Color("464b4f"))
		if left:
			_sq(k, mx + 48, 201, mx + 61, 359, 0.85, Color("202a30"))    # the truck's own side shows at the inner edge
		else:
			_sq(k, mx + 5, 201, mx + 18, 359, 0.85, Color("202a30"))
		_sq(k, mx + 14, 372, mx + 52, 408, 0.86, BLACK)                  # small convex mirror below
		_sq(k, mx + 17, 375, mx + 49, 405, 0.855, Color("7fa6b4"))

# ---------------------------------------------------------------- dashboard
static func _dash(k: MeshKit) -> void:
	var far := 1.3
	k.quad(_on(-1.8, far), _on(1.8, far), _on(1.8, 0.45), _on(-1.8, 0.45), Vector3.UP, DASH)
	k.quad(_on(-1.8, far), _on(1.8, far), _on(1.8, far - 0.1), _on(-1.8, far - 0.1), Vector3.UP, DASH_EDGE)
	for i in 16:                                                    # the demister slots along the glass
		var x := -1.2 + i * 0.16
		k.quad(_on(x, far - 0.035), _on(x + 0.1, far - 0.035), _on(x + 0.1, far - 0.07), _on(x, far - 0.07), Vector3.UP, BLACK)
	# wipers at rest on the glass
	_sp(k, [Vector2(150, 458), Vector2(620, 447), Vector2(620, 456), Vector2(150, 468)], 1.36, BLACK)
	_sp(k, [Vector2(660, 447), Vector2(1090, 458), Vector2(1090, 468), Vector2(660, 456)], 1.36, BLACK)
	# instrument hood: a lip over the face, the face itself, a skirt down to the dash
	k.quad(S(FACE.position.x - 4, FACE.position.y - 16, 0.78), S(FACE.end.x + 4, FACE.position.y - 16, 0.78), S(FACE.end.x + 4, FACE.position.y - 34, 1.05), S(FACE.position.x - 4, FACE.position.y - 34, 1.05), Vector3(0, 1, 0.3), Color("2a3238"))
	_sq(k, FACE.position.x - 4, FACE.position.y - 16, FACE.end.x + 4, FACE.position.y + 2, 0.78, Color("151c21"))
	_sq(k, FACE.position.x, FACE.position.y, FACE.end.x, FACE.end.y, 0.8, DARK)
	_sq(k, FACE.position.x, FACE.end.y, FACE.end.x, FACE.end.y + 18, 0.8, Color("0d1318"))
	# radio and heater block on the passenger side
	k.box(_on(-0.82, 0.92, 0.035), Vector3(0.36, 0.07, 0.13), Color("1b2227"))
	k.quad(_on(-0.95, 0.97, 0.072), _on(-0.75, 0.97, 0.072), _on(-0.75, 0.94, 0.072), _on(-0.95, 0.94, 0.072), Vector3.UP, Color("4fae7f"))
	for x in [-0.66, -0.6]:
		k.cylinder(_on(x, 0.86, 0.07), 0.014, 0.03, 8, SWITCH, 1)
	# louvred air vents
	for vx in [-0.5, 0.78, 1.06]:
		_vent(k, vx, 1.06)
	# switch panel on the driver's side: rockers, then a red hazard button
	k.box(_on(0.66, 0.86, 0.012), Vector3(0.36, 0.02, 0.1), Color("171d22"))
	for j in 6:
		k.box(_on(0.52 + j * 0.056, 0.86, 0.03), Vector3(0.036, 0.022, 0.05), Color("e0463a") if j == 5 else (Color("ffb349") if j == 2 else SWITCH))
	# a lid line and handle for the glove box
	k.box(_on(-1.2, 0.8, 0.004), Vector3(0.7, 0.006, 0.02), Color("171d22"))
	k.box(_on(-1.2, 0.74, 0.008), Vector3(0.1, 0.012, 0.03), SWITCH)

static func _vent(k: MeshKit, x: float, d: float) -> void:
	k.box(_on(x, d, 0.02), Vector3(0.17, 0.04, 0.075), Color("14191d"))
	for j in 4:
		k.box(_on(x, d - 0.027 + j * 0.018, 0.045), Vector3(0.15, 0.006, 0.008), DASH_EDGE)

# ---------------------------------------------------------------- hanging charms (tassels, marigold garland, lemon and chillies)
static func _charms(k: MeshKit) -> void:
	for tx in [520.0, 560.0]:
		var top := S(tx, 64, 0.9)
		k.blob(top + Vector3(0, -0.012, 0), Vector3(0.018, 0.018, 0.014), 6, 3, Color("c4352a"))
		for j in 5:
			var off := (j - 2) * 0.006
			k.quad(top + Vector3(off - 0.003, -0.02, 0), top + Vector3(off + 0.003, -0.02, 0), top + Vector3(off + 0.004, -0.16, 0), top + Vector3(off - 0.004, -0.16, 0), Vector3.BACK, Color("f2b632") if j % 2 == 0 else Color("c4352a"))
	for i in 26:                                                     # marigold garland sagging across the top left, below the HUD panel
		var u := i / 25.0
		var p := S(96.0 + 300.0 * u, 112.0 + 24.0 * sin(PI * u), 0.9)
		k.blob(p, Vector3(0.014, 0.013, 0.01), 5, 3, Color("f08a24") if i % 2 == 0 else Color("f6b21d"), i, 0.2)
	var hang := S(1052, 64, 0.9)                                     # lemon and green chillies on a string
	k.quad(hang, hang + Vector3(0.002, 0, 0), hang + Vector3(0.002, -0.12, 0), hang + Vector3(0, -0.12, 0), Vector3.BACK, Color("d8cfae"))
	k.blob(hang + Vector3(0, -0.14, 0), Vector3(0.03, 0.026, 0.026), 8, 4, Color("e8d23a"))
	for j in 3:
		var cx := (j - 1) * 0.022
		k.quad(hang + Vector3(cx - 0.006, -0.17, 0), hang + Vector3(cx + 0.006, -0.17, 0), hang + Vector3(cx + 0.002, -0.27, 0), hang + Vector3(cx - 0.002, -0.27, 0), Vector3.BACK, Color("3f8f3a"))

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
	var segs := 32
	var tube := 6
	var r := 0.022
	var rim := Color("12171b")
	for i in segs:
		var t0 := TAU * i / segs
		var t1 := TAU * (i + 1) / segs
		var col := Color("ffb349") if (i == 7 or i == 8) else rim          # a bright mark at 12 o'clock shows the turn
		for s in tube:
			var f0 := TAU * s / tube
			var f1 := TAU * (s + 1) / tube
			var fm := (f0 + f1) * 0.5
			var tm := (t0 + t1) * 0.5
			var out := Vector3(cos(tm) * cos(fm), sin(tm) * cos(fm), sin(fm))
			k.quad(_ring(t0, f0, r), _ring(t0, f1, r), _ring(t1, f1, r), _ring(t1, f0, r), out, col)
	for ang in [PI, 0.0, -PI * 0.5]:                                       # three spokes, left, right and down
		var d := Vector3(cos(ang), sin(ang), 0.0)
		k.quad(d * 0.05 + Vector3(-d.y, d.x, 0) * 0.024, d * (WHEEL_RADIUS - 0.015) + Vector3(-d.y, d.x, 0) * 0.02, d * (WHEEL_RADIUS - 0.015) - Vector3(-d.y, d.x, 0) * 0.02, d * 0.05 - Vector3(-d.y, d.x, 0) * 0.024, Vector3.BACK, Color("1b2227"))
	k.cylinder(Vector3(0, 0, 0.01), 0.068, 0.045, 14, Color("1b2227"), 2)
	k.cylinder(Vector3(0, 0, 0.034), 0.046, 0.02, 12, Color("2f3a42"), 2)
	var mat := MeshKit.material(0.7)
	var mi := MeshInstance3D.new()
	mi.mesh = k.to_mesh(mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spin.add_child(mi)
	return base

# A point on the wheel rim tube: t is the angle round the wheel, f the angle round the tube.
static func _ring(t: float, f: float, r: float) -> Vector3:
	var e := Vector3(cos(t), sin(t), 0.0)
	return e * WHEEL_RADIUS + (e * cos(f) + Vector3(0, 0, sin(f))) * r
