extends Control
# Gauges for the right-hand-drive cab, drawn with 2D primitives only (no textures, no extra viewport), over the
# 3D cab interior of core/cab_interior.gd (pillars, mirrors, dashboard, steering wheel).
# The same script serves three layers, chosen by `layer` before the node is added:
#   "frame": the dial faces on the instrument face. Drawn once.
#   "dash":  needles, lamps and digital speed. Redrawn every frame the cab is shown.
#   "rear":  the bezel shown while the rear-view action is held.
# Coordinates are the 1280 x 720 design space; the parent scales them for the lower resolution.
# Mirrors are frames only. Live mirror images would need a second camera and viewport, which this
# integrated GPU cannot afford yet; the Z key gives a rear view instead.

@export var layer := "frame"

const SPEEDO := Vector2(540, 604)
const TACHO := Vector2(740, 604)
const FUEL := Vector2(865, 606)
const AXLE := Vector2(415, 606)
const OY := -64.0                    # the gauges sit 64 px higher than the old drawn cab, so the 3D wheel has room below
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
	# The cab itself (pillars, mirrors, dashboard, steering wheel) is 3D now: see core/cab_interior.gd.
	# This layer only draws the dial faces, on the instrument face that the 3D cab leaves for them.
	draw_set_transform(Vector2(0, OY))
	draw_rect(Rect2(372, 534, 540, 120), Color("0a1014"))
	_dial_face(SPEEDO, 46.0, 120.0, 10.0, 2, "km/h")
	_dial_face(TACHO, 46.0, 30.0, 5.0, 1, "x100 rpm", 28.0)
	_dial_face(FUEL, 27.0, 1.0, 0.25, 2, "")
	_text(FUEL + Vector2(-25, 22), "E", 11, Color("cfe0da"))
	_text(FUEL + Vector2(17, 22), "F", 11, Color("cfe0da"))
	_dial_face(AXLE, 27.0, 1.2, 0.2, 5, "", 1.0)
	_text(AXLE + Vector2(0, 40), "REAR AXLE", 10, Color("8fb3a9"), 70.0)
	_text(FUEL + Vector2(0, 40), "FUEL", 10, Color("8fb3a9"), 50.0)

# ------------------------------------------------------------------ dynamic dash
func _draw_dash() -> void:
	draw_set_transform(Vector2(0, OY))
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

# ------------------------------------------------------------------ rear view bezel
func _draw_rear() -> void:
	var col := Color("0b1013")
	draw_rect(Rect2(0, 0, 1280, 58), col)
	draw_rect(Rect2(0, 662, 1280, 58), col)
	draw_rect(Rect2(0, 58, 60, 604), col)
	draw_rect(Rect2(1220, 58, 60, 604), col)
	draw_rect(Rect2(60, 58, 1160, 604), Color("36505c"), false, 3.0)
