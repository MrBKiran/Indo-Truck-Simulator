extends Control
# The small GPS unit on the screen: a turn arrow, the next instruction with its distance, and one line of trip
# information. It only draws what road.gd gives it (the info dictionary of core/gps.gd), so it holds no game state.
# It stays on screen when the other info panels are hidden, because it is the route guidance itself.

const PANEL := Color(0.06, 0.12, 0.15, 0.82)
const EDGE := Color("42cfb2")
const ARROW := Color("f4fbf8")

var info := {"ok": false, "text": "", "dist_m": 0.0, "to_turn_m": 0.0, "turn": "none", "arrow": 0}
var line2 := ""

func set_state(i: Dictionary, second: String) -> void:
	if String(i.get("text", "")) != String(info.get("text", "")) or second != line2 or String(i.get("turn", "")) != String(info.get("turn", "")):
		info = i
		line2 = second
		queue_redraw()

# One line of text, made smaller until it fits: an instruction that is cut off is worse than a small one.
func _fit(f: Font, at: Vector2, text: String, room: float, px: int, col: Color) -> void:
	while px > 12 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
		px -= 1
	draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, room, px, col)

# The layout for the unit on the dashboard: a big arrow, the distance, the instruction, then the time and weather.
func _draw_unit(w: float, h: float) -> void:
	draw_rect(Rect2(0, 0, w, h), Color("10231f"))
	draw_rect(Rect2(0, h - 58, w, 58), Color("0a1614"))
	var c := Vector2(96, 104)
	draw_circle(c, 78.0, Color("1d6a5b"))
	_arrow(c, 58.0, String(info.get("turn", "none")), int(info.get("arrow", 0)))
	var f := ThemeDB.fallback_font
	var words := String(info.get("text", ""))
	var far := ""
	var at := words.rfind(" in ")
	if at > 0:
		far = words.substr(at + 4)
		words = words.substr(0, at)
	var col := ARROW if bool(info.get("ok", false)) else Color("ffb349")
	draw_string(f, Vector2(194, 128), far, HORIZONTAL_ALIGNMENT_LEFT, w - 204, 72, col)
	_fit(f, Vector2(20, 226), words, w - 36.0, 40, col)
	draw_string(f, Vector2(20, h - 18), line2, HORIZONTAL_ALIGNMENT_LEFT, w - 36, 32, Color("a9d6cc"))

func _draw() -> void:
	var w := size.x
	var h := size.y
	if h > 200.0:
		_draw_unit(w, h)
		return
	draw_rect(Rect2(0, 0, w, h), PANEL)
	draw_rect(Rect2(0, 0, w, 2), EDGE)
	var c := Vector2(h * 0.5, h * 0.5)
	draw_circle(c, h * 0.4, Color(0.1, 0.26, 0.3, 1.0))
	_arrow(c, h * 0.3, String(info.get("turn", "none")), int(info.get("arrow", 0)))
	var f := ThemeDB.fallback_font
	var col := ARROW if bool(info.get("ok", false)) else Color("ffb349")
	_fit(f, Vector2(h + 6.0, h * 0.5 - 2.0), String(info.get("text", "")), w - h - 14.0, 19, col)
	draw_string(f, Vector2(h + 6.0, h - 12.0), line2, HORIZONTAL_ALIGNMENT_LEFT, w - h - 14.0, 13, Color("a9d6cc"))

# Draws the arrow for a manoeuvre: straight on, turns, slip road, merge, U-turn, arrival, or a cross when lost.
func _arrow(c: Vector2, r: float, turn: String, dir: int) -> void:
	if turn == "arrive":
		draw_rect(Rect2(c.x - r * 0.45, c.y - r * 0.7, r * 0.12, r * 1.4), ARROW)
		draw_colored_polygon(PackedVector2Array([Vector2(c.x - r * 0.33, c.y - r * 0.7), Vector2(c.x + r * 0.6, c.y - r * 0.35), Vector2(c.x - r * 0.33, c.y)]), Color("42cfb2"))
		return
	if turn == "off" or turn == "wrong_way" or turn == "none":
		draw_line(c + Vector2(-r * 0.6, -r * 0.6), c + Vector2(r * 0.6, r * 0.6), Color("ffb349"), 4.0)
		draw_line(c + Vector2(r * 0.6, -r * 0.6), c + Vector2(-r * 0.6, r * 0.6), Color("ffb349"), 4.0)
		return
	var angle := 0.0
	match turn:
		"left":
			angle = -PI * 0.5
		"right":
			angle = PI * 0.5
		"uturn":
			angle = PI
		"exit":
			angle = PI * 0.25 * (1.0 if dir >= 0 else -1.0)
		"merge":
			angle = -PI * 0.12
	var pts := PackedVector2Array([Vector2(0, -r), Vector2(r * 0.62, -r * 0.15), Vector2(r * 0.22, -r * 0.15), Vector2(r * 0.22, r * 0.8),
		Vector2(-r * 0.22, r * 0.8), Vector2(-r * 0.22, -r * 0.15), Vector2(-r * 0.62, -r * 0.15)])
	var rot := PackedVector2Array()
	for p in pts:
		rot.append(c + p.rotated(angle))
	draw_colored_polygon(rot, ARROW)
