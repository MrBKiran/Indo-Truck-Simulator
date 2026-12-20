extends Control
# Right-hand-drive cab overlay, drawn with 2D primitives only (no textures, no extra viewport).
# The same script serves three layers, chosen by `layer` before the node is added:
#   "frame": pillars, header, mirror housings, dash top and dial faces. Drawn once.
#   "dash":  needles, lamps, digital speed and the steering wheel. Redrawn every frame the cab is shown.
#   "rear":  the bezel shown while the rear-view action is held.
# Coordinates are the 1280 x 720 design space; the parent scales them for the lower resolution.
# Mirrors are frames only. Live mirror images would need a second camera and viewport, which this
# integrated GPU cannot afford yet; the Z key gives a rear view instead.

@export var layer := "frame"

const SPEEDO := Vector2(540, 604)
const TACHO := Vector2(740, 604)
const FUEL := Vector2(865, 606)
const AXLE := Vector2(415, 606)
const WHEEL_C := Vector2(640, 742)
const WHEEL_R := Vector2(236, 108)
const START_DEG := 135.0
const SWEEP_DEG := 270.0

var st := {"kmh": 0.0, "rpm": 0.0, "gear": 1, "gear_text": "P", "wheel": 0.0, "fuel": 1.0, "rear_load": 0.0,
	"parked": true, "reverse": false, "slip": false, "overload": false, "damage": 0.0}
var font: Font = ThemeDB.fallback_font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1280, 720)

func set_state(d: Dictionary) -> void:
	st = d
	queue_redraw()

func _draw() -> void:
	match layer:
		"frame":
			_draw_frame()
		"dash":
			_draw_dash()
		"rear":
			_draw_rear()

# ------------------------------------------------------------------ helpers
func _ang(frac: float) -> float:
	return deg_to_rad(START_DEG + SWEEP_DEG * clampf(frac, 0.0, 1.0))

func _text(p: Vector2, s: String, sz: int, col: Color, w := 0.0) -> void:
	if w > 0.0:
		draw_string(font, Vector2(p.x - w * 0.5, p.y), s, HORIZONTAL_ALIGNMENT_CENTER, w, sz, col)
	else:
		draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)

func _dial_face(c: Vector2, r: float, maxv: float, step: float, label_every: int, unit: String, red_from := -1.0) -> void:
	draw_circle(c, r + 5.0, Color("0a1014"))
	draw_circle(c, r, Color("17222a"))
	if red_from >= 0.0:
		draw_arc(c, r - 4.0, _ang(red_from / maxv), _ang(1.0), 12, Color("c0392b"), 4.0)
	var n := int(round(maxv / step))
	for i in n + 1:
		var f := float(i) / n
		var a := _ang(f)
		var long := i % label_every == 0
		var r0 := r - (11.0 if long else 7.0)
		draw_line(c + Vector2(cos(a), sin(a)) * r0, c + Vector2(cos(a), sin(a)) * (r - 2.0), Color("d8e4e0"), 2.0 if long else 1.0)
		if long and r > 30.0:
			var tp := c + Vector2(cos(a), sin(a)) * (r - 21.0)
			_text(tp + Vector2(0, 4), str(int(round(f * maxv))), 11, Color("cfe0da"), 30.0)
	if unit != "":
		_text(c + Vector2(0, r * 0.84), unit, 10, Color("8fb3a9"), 60.0)

func _needle(c: Vector2, r: float, frac: float, col: Color) -> void:
	var a := _ang(frac)
	var tip := c + Vector2(cos(a), sin(a)) * (r - 8.0)
	draw_line(c - Vector2(cos(a), sin(a)) * 6.0, tip, col, 3.0)
	draw_circle(c, 5.0, Color("0a1014"))

func _lamp(pos: Vector2, label: String, on: bool, col: Color) -> void:
	draw_rect(Rect2(pos, Vector2(52, 17)), col if on else Color("1f2b33"))
	draw_rect(Rect2(pos, Vector2(52, 17)), Color("0a1014"), false, 1.0)
	_text(pos + Vector2(0, 13), label, 11, Color("101820") if on else Color("5d7480"), 52.0)

# ------------------------------------------------------------------ static frame
func _draw_frame() -> void:
	var dark := Color("121a21")
	var mid := Color("1d2831")
	# Header and pillars. The right one is nearer the driver, so it looks thicker.
	draw_rect(Rect2(0, 0, 1280, 30), dark)
	draw_rect(Rect2(0, 30, 1280, 3), Color("0b1116"))
	draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(74, 0), Vector2(34, 548), Vector2(0, 548)]), dark)
	draw_colored_polygon(PackedVector2Array([Vector2(1280, 0), Vector2(1128, 0), Vector2(1196, 548), Vector2(1280, 548)]), dark)
	# Mirror housings and arms.
	for mx in [84.0, 1136.0]:
		draw_line(Vector2(mx + (-10.0 if mx < 640.0 else 76.0), 300), Vector2(mx + (-24.0 if mx < 640.0 else 90.0), 330), Color("0b1116"), 6.0)
		draw_rect(Rect2(mx, 196, 66, 168), Color("0b1116"))
		draw_rect(Rect2(mx + 5, 201, 56, 158), Color("2b4450"))
		draw_rect(Rect2(mx + 5, 201, 56, 40), Color("3d6070"))
	# Dash top, lip and body.
	draw_colored_polygon(PackedVector2Array([Vector2(0, 566), Vector2(300, 532), Vector2(980, 532), Vector2(1280, 566), Vector2(1280, 720), Vector2(0, 720)]), mid)
	draw_polyline(PackedVector2Array([Vector2(0, 566), Vector2(300, 532), Vector2(980, 532), Vector2(1280, 566)]), Color("34444f"), 3.0)
	# Passenger side: glove box and vents.
	draw_rect(Rect2(70, 604, 250, 84), Color("25323c"))
	draw_rect(Rect2(70, 604, 250, 84), Color("0b1116"), false, 2.0)
	for i in 4:
		draw_rect(Rect2(110 + i * 54, 570, 40, 7), Color("0b1116"))
	# Instrument cluster housing and dial faces.
	draw_rect(Rect2(372, 534, 540, 120), Color("0a1014"))
	_dial_face(SPEEDO, 46.0, 120.0, 10.0, 2, "km/h")
	_dial_face(TACHO, 46.0, 30.0, 5.0, 1, "x100 rpm", 28.0)
	_dial_face(FUEL, 27.0, 1.0, 0.25, 2, "")
	_text(FUEL + Vector2(-25, 22), "E", 11, Color("cfe0da"))
	_text(FUEL + Vector2(17, 22), "F", 11, Color("cfe0da"))
	_dial_face(AXLE, 27.0, 1.2, 0.2, 5, "", 1.0)
	_text(AXLE + Vector2(0, 40), "REAR AXLE", 10, Color("8fb3a9"), 70.0)
	_text(FUEL + Vector2(0, 40), "FUEL", 10, Color("8fb3a9"), 50.0)
	# Right door edge.
	draw_rect(Rect2(1196, 548, 84, 172), Color("182229"))

# ------------------------------------------------------------------ dynamic dash
func _draw_dash() -> void:
	var kmh: float = st["kmh"]
	_needle(SPEEDO, 46.0, kmh / 120.0, Color("ffb349"))
	_needle(TACHO, 46.0, float(st["rpm"]) / 3000.0, Color("ffb349"))
	_needle(FUEL, 27.0, float(st["fuel"]), Color("ffb349"))
	_needle(AXLE, 27.0, float(st["rear_load"]) / 1.2, Color("ff6b4d") if float(st["rear_load"]) > 1.0 else Color("7fe3c9"))
	# Digital block between the two big dials.
	_text(Vector2(640, 592), "%d" % roundi(absf(kmh)), 32, Color("f4f1e4"), 80.0)
	_text(Vector2(640, 606), "km/h", 11, Color("8fb3a9"), 80.0)
	var g: String = st["gear_text"]
	var gt: String = g if g == "P" or g == "R" else "D%d" % int(st["gear"])
	_text(Vector2(640, 623), gt, 17, Color("7fe3c9"), 80.0)
	# Lamps.
	var y := 537.0
	_lamp(Vector2(430, y), "PARK", st["parked"], Color("e0463a"))
	_lamp(Vector2(486, y), "REV", st["reverse"], Color("f2f2f2"))
	_lamp(Vector2(542, y), "SLIP", st["slip"], Color("ffb349"))
	_lamp(Vector2(598, y), "LOAD", st["overload"], Color("ff6b4d"))
	_lamp(Vector2(654, y), "FUEL", float(st["fuel"]) < 0.15, Color("ffb349"))
	_lamp(Vector2(710, y), "DMG", float(st["damage"]) > 0.35, Color("e0463a"))
	_draw_wheel()

func _draw_wheel() -> void:
	var rot := float(st["wheel"]) * deg_to_rad(150.0)
	var rim := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 49:
		var a := TAU * i / 48.0
		rim.append(WHEEL_C + Vector2(cos(a) * WHEEL_R.x, sin(a) * WHEEL_R.y))
		inner.append(WHEEL_C + Vector2(cos(a) * (WHEEL_R.x - 9.0), sin(a) * (WHEEL_R.y - 4.0)))
	draw_polyline(rim, Color("0c1217"), 20.0)
	draw_polyline(inner, Color("27343d"), 3.0)
	# Three spokes in a T (left, right, down). Unlike an even Y, this shows how far the wheel has turned.
	for base in [PI, 0.0, PI * 0.5]:
		var a: float = rot + base
		draw_line(WHEEL_C, WHEEL_C + Vector2(cos(a) * (WHEEL_R.x - 6.0), sin(a) * (WHEEL_R.y - 3.0)), Color("0c1217"), 26.0)
	# A bright band at the 12 o'clock point shows how far the wheel is turned.
	var m := rot - PI * 0.5
	draw_line(WHEEL_C + Vector2(cos(m) * (WHEEL_R.x - 14.0), sin(m) * (WHEEL_R.y - 6.0)),
		WHEEL_C + Vector2(cos(m) * (WHEEL_R.x + 10.0), sin(m) * (WHEEL_R.y + 4.0)), Color("ffb349"), 6.0)

# ------------------------------------------------------------------ rear view bezel
func _draw_rear() -> void:
	var col := Color("0b1013")
	draw_rect(Rect2(0, 0, 1280, 58), col)
	draw_rect(Rect2(0, 662, 1280, 58), col)
	draw_rect(Rect2(0, 58, 60, 604), col)
	draw_rect(Rect2(1220, 58, 60, 604), col)
	draw_rect(Rect2(60, 58, 1160, 604), Color("36505c"), false, 3.0)
