extends Control
# The office screen (U at a depot): pages on top, rows below, a note about the chosen row at the foot. Up and Down choose,
# Left and Right turn the page, Enter acts, U or Esc closes. It only draws and moves the cursor; core/office.gd has the
# rows. Caller: road.gd, which passes it the input events first while it is open.

const Office = preload("res://core/office.gd")
const Money = preload("res://core/money.gd")

const BACK := Color(0.055, 0.115, 0.14, 0.97)
const LINE := Color("35595f")
const TEXT := Color("f1f4ec")
const DIM := Color("8fa9a6")
const GOLD := Color("ffbf5c")
const PICK := Color("1d5a58")
const SHOWN := 11
const ROW_H := 34.0

var run = null
var veh = null
var page := 0
var at := 0
var top := 0
var list: Array = []
var message := ""

func open(run_in, veh_in) -> void:
	run = run_in
	veh = veh_in
	page = 0
	message = ""
	visible = true
	refresh(true)

func refresh(home := false) -> void:
	list = Office.rows(run, page)
	at = run.offer_i if home and page == 0 and run.idle() else clampi(0 if home else at, 0, maxi(list.size() - 1, 0))
	at = clampi(at, 0, maxi(list.size() - 1, 0))
	top = clampi(top, maxi(at - SHOWN + 1, 0), at)
	queue_redraw()

# True when the event was for this screen. `acted` tells the caller that something may have changed.
func key(event: InputEvent) -> Dictionary:
	var out := {"used": true, "acted": false}
	if not event.is_pressed():
		return out
	var k := (event as InputEventKey).keycode if event is InputEventKey else KEY_NONE
	var b := (event as InputEventJoypadButton).button_index if event is InputEventJoypadButton else JOY_BUTTON_INVALID
	if k in [KEY_DOWN, KEY_S] or b == JOY_BUTTON_DPAD_DOWN:
		at = mini(at + 1, list.size() - 1)
	elif k in [KEY_UP, KEY_W] or b == JOY_BUTTON_DPAD_UP:
		at = maxi(at - 1, 0)
	elif k in [KEY_RIGHT, KEY_D, KEY_TAB] or b == JOY_BUTTON_DPAD_RIGHT:
		page = (page + 1) % Office.PAGES.size()
		top = 0
		message = ""
		refresh(true)
	elif k in [KEY_LEFT, KEY_A] or b == JOY_BUTTON_DPAD_LEFT:
		page = posmod(page - 1, Office.PAGES.size())
		top = 0
		message = ""
		refresh(true)
	elif k in [KEY_ENTER, KEY_KP_ENTER] or b == JOY_BUTTON_A:
		if event is InputEventKey and event.echo:
			return out
		if not list.is_empty() and String(list[at]["act"]) != "":
			Office.choose(run, veh, list[at])
			message = String(run.last_result["text"])
			out["acted"] = true
		refresh()
	elif k in [KEY_U, KEY_ESCAPE] or b in [JOY_BUTTON_B, JOY_BUTTON_START, JOY_BUTTON_RIGHT_STICK]:
		visible = false
	top = clampi(top, maxi(at - SHOWN + 1, 0), at)
	queue_redraw()
	return out

func _draw() -> void:
	if run == null:
		return
	var w := size.x
	var h := size.y
	var f := ThemeDB.fallback_font
	draw_rect(Rect2(0, 0, w, h), BACK)
	draw_rect(Rect2(0, 0, w, 3), GOLD)
	draw_string(f, Vector2(24, 38), "OFFICE    %s" % run.dname(run.home), HORIZONTAL_ALIGNMENT_LEFT, w * 0.6, 22, GOLD)
	draw_string(f, Vector2(w * 0.5, 38), "Savings %s     Business %s" % [Money.to_text(run.ledger.balance("driver")), Money.to_text(run.ledger.balance("owner"))], HORIZONTAL_ALIGNMENT_RIGHT, w * 0.5 - 24, 16, TEXT)
	var x := 24.0
	for i in Office.PAGES.size():
		var tw := f.get_string_size(Office.PAGES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 26.0
		if i == page:
			draw_rect(Rect2(x, 54, tw, 30), PICK)
		draw_string(f, Vector2(x + 13, 75), Office.PAGES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, TEXT if i == page else DIM)
		x += tw + 6.0
	draw_line(Vector2(24, 88), Vector2(w - 24, 88), LINE, 1.0)
	for j in SHOWN:
		var i := top + j
		if i >= list.size():
			break
		var r: Dictionary = list[i]
		var y := 98.0 + j * ROW_H
		if i == at:
			draw_rect(Rect2(18, y, w - 36, ROW_H - 3), PICK)
		var col := TEXT if bool(r["on"]) else DIM
		draw_string(f, Vector2(30, y + 22), String(r["text"]), HORIZONTAL_ALIGNMENT_LEFT, w - 300, 17, col)
		draw_string(f, Vector2(w - 262, y + 22), String(r["right"]), HORIZONTAL_ALIGNMENT_RIGHT, 232, 17, GOLD if bool(r["on"]) else DIM)
	if list.size() > SHOWN:
		var full := SHOWN * ROW_H
		draw_rect(Rect2(w - 12, 98 + full * top / list.size(), 4, full * SHOWN / list.size()), LINE)
	draw_line(Vector2(24, h - 90), Vector2(w - 24, h - 90), LINE, 1.0)
	draw_multiline_string(f, Vector2(24, h - 68), message if message != "" else (String(list[at]["note"]) if not list.is_empty() else ""), HORIZONTAL_ALIGNMENT_LEFT, w - 48, 15, 2, GOLD if message != "" else TEXT)
	draw_string(f, Vector2(24, h - 20), "Up / Down  choose        Left / Right  page        Enter  do it        U  close", HORIZONTAL_ALIGNMENT_LEFT, w - 48, 14, DIM)
