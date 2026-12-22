extends Control
# The gauges of the cab, drawn with 2D primitives. `layer` is chosen before the node is added:
#   "cluster": the whole instrument cluster (1024 x 308), drawn into the small picture that core/cab_interior.gd shows on the
#              dashboard. set_state() gives it new values.
#   "rear":    the bezel shown on the screen while the rear-view action is held (1280 x 720).

@export var layer := "cluster"

const START_DEG := 135.0
const SWEEP_DEG := 270.0
const FACE := Color("0d0e10")
const INK := Color("e9ece8")
const DIM := Color("8f9a98")
const NEEDLE := Color("ff5a36")

var st := {"kmh": 0.0, "rpm": 0.0, "gear": 1, "gear_text": "P", "wheel": 0.0, "fuel": 1.0, "rear_load": 0.0,
	"parked": true, "reverse": false, "slip": false, "overload": false, "damage": 0.0}
var font: Font = ThemeDB.fallback_font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1280, 720) if layer == "rear" else Vector2(1024, 308)

func set_state(d: Dictionary) -> void:
	st = d
	queue_redraw()

func _draw() -> void:
	if layer == "rear":
		_draw_rear()
	else:
		_draw_cluster()

func _ang(frac: float) -> float:
	return deg_to_rad(START_DEG + SWEEP_DEG * clampf(frac, 0.0, 1.0))

func _text(p: Vector2, s: String, sz: int, col: Color, w: float) -> void:
	draw_string(font, Vector2(p.x - w * 0.5, p.y), s, HORIZONTAL_ALIGNMENT_CENTER, w, sz, col)

# A round instrument: chrome ring, ticks, numbers, an optional red zone, and the needle at `value`.
func _dial(c: Vector2, r: float, maxv: float, steps: int, every: int, label_div: float, value: float, unit: String, red_from := -1.0) -> void:
	draw_circle(c, r + 9.0, Color("8d9194"))
	draw_circle(c, r + 6.0, Color("3a3d40"))
	draw_circle(c, r, FACE)
	if red_from >= 0.0:
		draw_arc(c, r - 7.0, _ang(red_from / maxv), _ang(1.0), 16, Color("d2281c"), 8.0)
	for i in steps + 1:
		var a := _ang(float(i) / steps)
		var d := Vector2(cos(a), sin(a))
		var long := i % every == 0
		draw_line(c + d * (r - (20.0 if long else 12.0)), c + d * (r - 3.0), INK, 4.0 if long else 2.0)
		if long and label_div > 0.0:
			_text(c + d * (r - 38.0) + Vector2(0, 8), str(roundi(maxv * i / steps / label_div)), 23, INK, 60.0)
	_text(c + Vector2(0, r * 0.52), unit, 19, DIM, r * 1.6)
	var f := _ang(value / maxv)
	var n := Vector2(cos(f), sin(f))
	draw_line(c - n * 16.0, c + n * (r - 16.0), NEEDLE, 6.0)
	draw_circle(c, 13.0, Color("2b2d30"))
	draw_circle(c, 8.0, Color("45484c"))

func _lamp(x: float, label: String, on: bool, col: Color) -> void:
	draw_rect(Rect2(x - 27.0, 262, 54, 24), col if on else Color("17191b"))
	_text(Vector2(x, 280), label, 15, Color("0b0c0d") if on else Color("454b4e"), 54.0)

func _draw_cluster() -> void:
	draw_rect(Rect2(0, 0, 1024, 308), Color("101113"))
	_dial(Vector2(302, 152), 126.0, 120.0, 24, 4, 1.0, float(st["kmh"]), "km/h")
	_dial(Vector2(722, 152), 126.0, 3000.0, 12, 2, 100.0, float(st["rpm"]), "rpm x100", 2600.0)
	_dial(Vector2(86, 170), 70.0, 1.2, 6, 5, 0.0, float(st["rear_load"]), "AXLE", 1.0)
	_dial(Vector2(938, 170), 70.0, 1.0, 4, 2, 0.0, float(st["fuel"]), "FUEL")
	_text(Vector2(890, 226), "E", 18, INK, 30.0)
	_text(Vector2(986, 226), "F", 18, INK, 30.0)
	draw_rect(Rect2(446, 40, 132, 176), Color("16211c"))                       # the small display between the dials
	_text(Vector2(512, 116), "%d" % roundi(absf(float(st["kmh"]))), 66, Color("cfe8c8"), 132.0)
	_text(Vector2(512, 142), "km/h", 20, Color("86a58a"), 132.0)
	var g: String = st["gear_text"]
	_text(Vector2(512, 196), g if g == "P" or g == "R" else "D%d" % int(st["gear"]), 42, Color("ffd08a"), 132.0)
	_lamp(360, "PARK", st["parked"], Color("e0463a"))
	_lamp(421, "REV", st["reverse"], Color("f2f2f2"))
	_lamp(482, "SLIP", st["slip"], Color("ffb349"))
	_lamp(543, "LOAD", st["overload"], Color("ff6b4d"))
	_lamp(604, "FUEL", float(st["fuel"]) < 0.15, Color("ffb349"))
	_lamp(665, "DMG", float(st["damage"]) > 0.35, Color("e0463a"))

# ------------------------------------------------------------------ rear view bezel
func _draw_rear() -> void:
	var col := Color("0b1013")
	draw_rect(Rect2(0, 0, 1280, 58), col)
	draw_rect(Rect2(0, 662, 1280, 58), col)
	draw_rect(Rect2(0, 58, 60, 604), col)
	draw_rect(Rect2(1220, 58, 60, 604), col)
	draw_rect(Rect2(60, 58, 1160, 604), Color("36505c"), false, 3.0)
