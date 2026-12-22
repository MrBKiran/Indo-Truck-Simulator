extends Control
# The map screen (M): every road of the loaded map with towns, depots, fuel, food and tolls. The truck and the way the GPS
# leads are drawn on it; any place or any spot on a road can be chosen, looked at as a route and handed to the GPS.
# It draws and answers input; road.gd owns the chosen destination (`waypoint`) and stops the world while this is open.

const RoadMap = preload("res://core/road_map.gd")
const Gps = preload("res://core/gps.gd")

const BACK := Color("16242a")
const PANEL := Color(0.055, 0.115, 0.14, 0.97)
const LINE := Color("35595f")
const TEXT := Color("f1f4ec")
const DIM := Color("8fa9a6")
const GOLD := Color("ffbf5c")
const PICK := Color("1d5a58")
const WAY := Color("ffb02e")                 # the route the GPS follows now
const PLAN := Color("4fd6ff")                # the route to the chosen place
const SIDE_W := 316.0                        # width of the list on the right
const FOOT_H := 58.0
const ROWS := 15
const TRUCK_PACE := 0.75                     # a loaded truck averages about this share of the road speeds

var map: RoadMap = null
var run = null
var pos := Vector2.ZERO
var yaw := 0.0
var goal := {}                               # what the GPS aims for now
var steps: Array = []                        # and its route
var waypoint := {}                           # the player's own destination, {} when the GPS follows the order
var centre := Vector2.ZERO                   # map metres in the middle of the picture
var scale_px := 0.12                         # pixels per metre
var least := 0.02
var places: Array = []                       # {"name", "note", "kind", "at", "goal"}
var pick := -1                               # chosen row of `places`, or -1
var spot := {}                               # chosen place: a row of `places` or a clicked spot on a road
var plan := {}                               # {"ok", "steps", "m", "s"} from the truck to `spot`
var top := 0
var lines: Array = []                        # per road: [points, box, colour, width at 1 px/m, smallest scale it shows at]
var chose := ""                              # "set" or "clear" for the caller, once
var message := ""
var _for := ""                               # map the lines were made for

func open(map_in: RoadMap, run_in, veh, goal_in: Dictionary, steps_in: Array, waypoint_in: Dictionary) -> void:
	map = map_in
	run = run_in
	pos = veh.pos
	yaw = veh.yaw
	goal = goal_in
	steps = steps_in
	waypoint = waypoint_in
	chose = ""
	message = ""
	if _for != String(map.manifest.get("map_id", "")) or lines.is_empty():
		_make_lines()
	_make_places()
	pick = -1
	spot = {}
	plan = {}
	_fit()
	visible = true
	queue_redraw()

# Shows the truck and the whole way ahead, or just the country round the truck when it is nearly there.
func _fit() -> void:
	var box := Rect2(pos, Vector2.ZERO)
	for s: Dictionary in steps.slice(1):
		box = box.merge(lines[int(s["e"])][1])
	centre = box.get_center()
	var room := picture().size - Vector2(160, 140)
	scale_px = clampf(minf(room.x / maxf(box.size.x, 1.0), room.y / maxf(box.size.y, 1.0)), least, 0.12)

func picture() -> Rect2:
	return Rect2(0.0, 0.0, size.x - SIDE_W, size.y - FOOT_H)

func to_screen(p: Vector2) -> Vector2:
	return (p - centre) * scale_px + picture().get_center()

func to_map(s: Vector2) -> Vector2:
	return (s - picture().get_center()) / scale_px + centre

# ---------------------------------------------------------------- what is on the map
func _make_lines() -> void:
	_for = String(map.manifest.get("map_id", ""))
	lines.clear()
	var all := Rect2()
	for e: Dictionary in map.edges:
		var pts: PackedVector3Array = e["pts"]
		var p := PackedVector2Array([Vector2(pts[0].x, pts[0].z)])
		for i in range(1, pts.size()):                    # leave out points that add less than 3 m of bend
			var q := Vector2(pts[i].x, pts[i].z)
			if i < pts.size() - 1:
				var far := Vector2(pts[mini(i + 4, pts.size() - 1)].x, pts[mini(i + 4, pts.size() - 1)].z)
				if Geometry2D.get_closest_point_to_segment(q, p[p.size() - 1], far).distance_to(q) < 1.0 and q.distance_to(p[p.size() - 1]) < 250.0:
					continue
			p.append(q)
		var box := Rect2(p[0], Vector2.ZERO)
		for q in p:
			box = box.expand(q)
		all = box if lines.is_empty() else all.merge(box)
		var look: Array = [Color("b9c4be"), 7.0, 0.0]
		match String(e["kind"]):
			"carriageway":
				look = [Color("f08a3c"), 11.0, 0.0]
			"link", "turnaround":
				look = [Color("d9a066"), 5.0, 0.05]
			"service", "access":
				look = [Color("8d9b98"), 5.0, 0.08]
			"street":
				look = [Color("5e7175"), 4.0, 0.14]
			_:
				if String(e["cls"]) in ["trunk", "primary", "secondary"]:
					look = [Color("f0d27a"), 8.0, 0.0]
				elif String(e["cls"]) == "unclassified":
					look = [Color("93a29f"), 5.0, 0.03]
		lines.append([p, box, look[0], look[1], look[2]])
	least = minf(picture().size.x / maxf(all.size.x + 800.0, 1.0), picture().size.y / maxf(all.size.y + 800.0, 1.0))
	scale_px = clampf(scale_px, least, 3.0)

func _make_places() -> void:
	places.clear()
	var order := {"depot": 0, "fuel": 1, "dhaba": 2, "town": 3}
	var target := String(run.goal_depot())
	for id: String in run.sites:
		var s: Dictionary = run.sites[id]
		var kind := String(s["kind"])
		if kind == "dhaba" and places.any(func(p: Dictionary) -> bool: return p["kind"] == "dhaba"):
			continue                                   # one entry for all its parking bays
		var g := {}
		if s.has("approach_node"):
			g = {"node": String(s["approach_node"]), "tail_m": float(s["tail_m"]), "edge": int(s["edge"]), "station_m": float(s["station_m"]), "name": String(s["name"])}
		else:
			g = goal_near(s["bay"]["c"], String(s.get("name", "the dhaba")))
		var note := {"depot": "Depot", "fuel": "Diesel", "dhaba": "Food and rest"}.get(kind, kind) as String
		if id == target:
			note = "Your order goes here"
		places.append({"name": String(s.get("name", "Highway dhaba")).capitalize(), "note": note, "kind": kind, "at": s["bay"]["c"], "goal": g, "order": id == target})
	for t: Dictionary in map.places:
		if String(t["kind"]) in ["town", "suburb", "village"]:
			var g := {}
			var barred := {}
			for tries in 12:                               # the nearest road a truck may legally reach from here
				g = goal_near(t["at"], String(t["name"]), barred)
				if g.is_empty() or plan_to(g)["ok"]:
					break
				barred[int(g["edge"])] = true
				g = {}
			if not g.is_empty():
				places.append({"name": t["name"], "note": String(t["kind"]).capitalize(), "kind": "town", "at": t["at"], "goal": g, "order": false})
	places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var x := -1 if a["order"] else int(order.get(a["kind"], 4))
		var y := -1 if b["order"] else int(order.get(b["kind"], 4))
		return x < y or (x == y and pos.distance_squared_to(a["at"]) < pos.distance_squared_to(b["at"])))

# The GPS goal for the spot on a through road nearest to p; {} when there is none within 1.5 km.
func goal_near(p: Vector2, name_: String, barred := {}) -> Dictionary:
	var ei := nearest_road(p, barred)
	if ei < 0:
		return {}
	var e: Dictionary = map.edges[ei]
	var s := float(Gps.station(map, ei, p)["s"])
	var from_start := {"node": String(e["from"]), "tail_m": s, "edge": ei, "station_m": s, "name": name_}
	if bool(e["oneway"]):
		return from_start
	var from_end := {"node": String(e["to"]), "tail_m": float(e["len"]) - s, "edge": ei, "station_m": s, "name": name_}
	from_start["other"] = from_end
	return from_start

func nearest_road(p: Vector2, barred := {}) -> int:
	var c := map.cell_of(p.x, p.y)
	var best := -1
	var least_d := 1500.0
	for ring in 7:
		if least_d < (ring - 1) * map.cell_m:
			break
		for i in range(-ring, ring + 1):
			for j in range(-ring, ring + 1):
				if maxi(absi(i), absi(j)) != ring:
					continue
				for code in map.seg_cells.get(c + Vector2i(i, j), PackedInt32Array()):
					@warning_ignore("integer_division")
					var ei: int = code / RoadMap.SEG_MUL
					if map.edges[ei]["kind"] == "street" or barred.has(ei):
						continue
					var a: Vector3 = map.edges[ei]["pts"][code % RoadMap.SEG_MUL]
					var b: Vector3 = map.edges[ei]["pts"][code % RoadMap.SEG_MUL + 1]
					var d := Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(p)
					if d < least_d:
						least_d = d
						best = ei
	return best

# The legal way from the truck to a goal, with its length in metres and driving time in seconds.
func plan_to(g: Dictionary) -> Dictionary:
	var none := {"ok": false, "steps": [], "m": 0.0, "s": 0.0}
	var here := nearest_road(pos)
	if g.is_empty() or here < 0:
		return none
	var e: Dictionary = map.edges[here]
	var st := Gps.station(map, here, pos)
	var fwd: bool = bool(e["oneway"]) or (st["t"] as Vector2).dot(Gps.heading(yaw)) >= 0.0
	var gone := float(st["s"]) if fwd else float(e["len"]) - float(st["s"])
	if here == int(g["edge"]):
		var ahead := (float(g["station_m"]) - float(st["s"])) * (1.0 if fwd else -1.0)
		if ahead >= -Gps.ARRIVED_M:
			return {"ok": true, "steps": [{"e": here, "fwd": fwd}], "m": maxf(ahead, 0.0), "s": maxf(ahead, 0.0) * 3.6 / (float(e["speed_kmh"]) * TRUCK_PACE)}
	var best := none
	for option: Dictionary in [g, g.get("other", {})]:
		if option.is_empty():
			continue
		var r := map.route_after(here, fwd, String(option["node"]))
		if not r["ok"]:
			continue
		var m := -gone + float(option["tail_m"])
		var s := -gone * 3.6 / float(e["speed_kmh"]) + float(option["tail_m"]) * 3.6 / float(map.edges[int(g["edge"])]["speed_kmh"])
		for q: Dictionary in r["steps"]:
			m += float(map.edges[int(q["e"])]["len"])
			s += float(map.edges[int(q["e"])]["cost"])
		if not best["ok"] or m < float(best["m"]):
			best = {"ok": true, "steps": r["steps"], "m": m, "s": s / TRUCK_PACE, "goal": option}
	return best

func choose(place: Dictionary, row: int) -> void:
	spot = place
	pick = row
	plan = plan_to(place["goal"])
	message = ""
	if row >= 0:
		top = clampi(top, maxi(row - ROWS + 1, 0), row)
		var s := to_screen(place["at"])
		if not picture().grow(-60.0).has_point(s):
			centre = place["at"]
	queue_redraw()

func choose_at(s: Vector2) -> void:
	var p := to_map(s)
	for i in places.size():
		if to_screen(places[i]["at"]).distance_to(s) < 13.0:
			choose(places[i], i)
			return
	var ei := nearest_road(p)
	if ei < 0 or Vector2(p - _on_road(ei, p)).length() * scale_px > 40.0:
		message = "Choose a spot on or beside a road"
		queue_redraw()
		return
	var at := _on_road(ei, p)
	var e: Dictionary = map.edges[ei]
	var road := String(e["ref"]) if String(e["ref"]) != "" else (String(e["name"]) if String(e["name"]) != "" else "road")
	choose({"name": "Spot on %s" % road, "note": "Your own place", "kind": "spot", "at": at, "goal": goal_near(at, "your spot on %s" % road), "order": false}, -1)

func _on_road(ei: int, p: Vector2) -> Vector2:
	var s := float(Gps.station(map, ei, p)["s"])
	var at: Vector3 = run.edge_at(ei, s)["p"]
	return Vector2(at.x, at.z)

func zoom(f: float, about: Vector2) -> void:
	var before := to_map(about)
	scale_px = clampf(scale_px * f, least, 3.0)
	centre += before - to_map(about)
	queue_redraw()

func _set_gps() -> void:
	if spot.is_empty():
		message = "First choose a place: Tab, or click on the map"
	elif not plan.get("ok", false):
		message = "There is no legal way there from here"
	else:
		waypoint = (plan.get("goal", spot["goal"]) as Dictionary).duplicate()
		waypoint.erase("other")
		waypoint["at"] = spot["at"]
		chose = "set"
		message = "The GPS now leads to %s" % String(spot["name"])
		steps = plan["steps"]
		goal = waypoint
	queue_redraw()

# ---------------------------------------------------------------- input
func key(event: InputEvent) -> void:
	if not event is InputEventKey or not event.is_pressed():
		return
	var step := 90.0 / scale_px
	match (event as InputEventKey).keycode:
		KEY_W, KEY_UP:
			centre.y -= step
		KEY_S, KEY_DOWN:
			centre.y += step
		KEY_A, KEY_LEFT:
			centre.x -= step
		KEY_D, KEY_RIGHT:
			centre.x += step
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD, KEY_PAGEUP:
			zoom(1.3, picture().get_center())
		KEY_MINUS, KEY_KP_SUBTRACT, KEY_PAGEDOWN:
			zoom(1.0 / 1.3, picture().get_center())
		KEY_TAB:
			if not places.is_empty():
				var row := posmod(pick + (-1 if (event as InputEventKey).shift_pressed else 1), places.size())
				choose(places[row], row)
		KEY_F:
			centre = pos
		KEY_ENTER, KEY_KP_ENTER:
			if not event.echo:
				_set_gps()
		KEY_BACKSPACE, KEY_DELETE:
			if not waypoint.is_empty():
				waypoint = {}
				chose = "clear"
				goal = run.goal()
				steps = plan_to(goal)["steps"]
				message = "The GPS follows your order again"
		KEY_M, KEY_ESCAPE:
			visible = false
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(1.2, event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.0 / 1.2, event.position)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.position.x > size.x - SIDE_W:
				var row := top + int((event.position.y - 62.0) / 30.0)
				if event.position.y > 62.0 and row < mini(places.size(), top + ROWS):
					choose(places[row], row)
				elif event.position.y > size.y - 118.0:
					_set_gps()
			elif picture().has_point(event.position):
				choose_at(event.position)
	elif event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		centre -= event.relative / scale_px
		queue_redraw()
	accept_event()

# ---------------------------------------------------------------- drawing
func _route(list: Array, col: Color, width: float) -> void:
	for s: Dictionary in list:
		var l: Array = lines[int(s["e"])]
		_road(l[0], col, width)

func _road(p: PackedVector2Array, col: Color, width: float) -> void:
	var q := PackedVector2Array()
	for v in p:
		q.append(to_screen(v))
	if q.size() > 1:
		draw_polyline(q, col, width, true)

func _draw() -> void:
	if map == null or run == null:
		return
	var f := ThemeDB.fallback_font
	var pic := picture()
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	var seen := Rect2(to_map(pic.position), pic.size / scale_px)
	for casing in 2:                                      # dark edges first, so that crossings look joined
		for l: Array in lines:
			if scale_px < float(l[4]) or not seen.intersects((l[1] as Rect2).grow(5.0)):
				continue
			var w := clampf(float(l[3]) * scale_px, 1.2 if float(l[3]) < 6.0 else 2.2, 26.0)
			_road(l[0], Color("0c1518") if casing == 0 else l[2], w + (2.0 if casing == 0 else 0.0))
	_route(steps, WAY, maxf(5.0, 6.0 * scale_px))
	if plan.get("ok", false) and chose != "set":
		_route(plan["steps"], PLAN, maxf(3.5, 4.0 * scale_px))
	var taken: Array = []
	for i in places.size():
		var p: Dictionary = places[i]
		var s := to_screen(p["at"])
		if not pic.has_point(s):
			continue
		var kind := String(p["kind"])
		if kind == "town":
			if p["note"] == "Village" and scale_px < 0.035 and i != pick:
				continue
			_name(f, s + Vector2(0, 5), p["name"], 17 if p["note"] == "Town" else 13, TEXT if p["note"] == "Town" else Color("c9d6d0"), taken, i == pick)
			continue
		var col: Color = {"depot": Color("42cfb2"), "fuel": Color("e5604f"), "dhaba": Color("c88bea")}.get(kind, DIM)
		draw_circle(s, 11.0, Color("0c1518"))
		draw_circle(s, 9.0, GOLD if p["order"] else col)
		draw_string(f, s + Vector2(-9, 5), {"depot": "D", "fuel": "F", "dhaba": "R"}.get(kind, "?"), HORIZONTAL_ALIGNMENT_CENTER, 18, 13, Color("0c1518"))
		if scale_px > 0.06 or i == pick or p["order"]:
			_name(f, s + Vector2(0, 26), p["name"], 13, GOLD if p["order"] else TEXT, taken, i == pick)
	for g: Dictionary in run.gates:
		var s := to_screen(g["origin"])
		if pic.has_point(s):
			draw_rect(Rect2(s - Vector2(6, 6), Vector2(12, 12)), Color("0c1518"))
			draw_rect(Rect2(s - Vector2(5, 5), Vector2(10, 10)), Color("ffe066"))
			_name(f, s + Vector2(0, 22), "Toll", 12, Color("ffe066"), taken, false)
	if not spot.is_empty():
		draw_arc(to_screen(spot["at"]), 16.0, 0.0, TAU, 28, PLAN, 3.0, true)
	if not waypoint.is_empty() and waypoint.has("at"):
		draw_arc(to_screen(waypoint["at"]), 13.0, 0.0, TAU, 28, WAY, 4.0, true)
	var me := to_screen(pos)
	var ahead := Gps.heading(yaw)
	var side := Vector2(-ahead.y, ahead.x)
	for grow: float in [4.0, 0.0]:
		draw_colored_polygon(PackedVector2Array([me + ahead * (16.0 + grow), me - ahead * (10.0 + grow) + side * (10.0 + grow), me - ahead * 5.0, me - ahead * (10.0 + grow) - side * (10.0 + grow)]),
			Color("0c1518") if grow > 0.0 else Color.WHITE)
	_scale_bar(f, pic)
	_side(f)
	draw_rect(Rect2(0, size.y - FOOT_H, size.x, FOOT_H), PANEL)
	draw_line(Vector2(0, size.y - FOOT_H), Vector2(size.x, size.y - FOOT_H), LINE, 1.0)
	draw_string(f, Vector2(18, size.y - 35), "W A S D or right-drag  move      + / -  or wheel  zoom      Tab or click  choose      Enter  set GPS      Backspace  back to your order      F  find truck      M  close",
		HORIZONTAL_ALIGNMENT_LEFT, size.x - 36, 14, TEXT)
	draw_string(f, Vector2(18, size.y - 12), "Map data © OpenStreetMap contributors (ODbL). Depots, fuel stations and tolls are invented for the game.", HORIZONTAL_ALIGNMENT_LEFT, size.x - 36, 13, DIM)

func _name(f: Font, at: Vector2, text: String, px: int, col: Color, taken: Array, always: bool) -> void:
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var box := Rect2(at.x - w * 0.5 - 2.0, at.y - px, w + 4.0, px + 4.0)
	if not always:
		for t: Rect2 in taken:
			if t.intersects(box):
				return
	if box.end.x > picture().end.x or box.end.y > picture().end.y:
		return
	taken.append(box)
	draw_string_outline(f, Vector2(at.x - w * 0.5, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6, Color("0c1518"))
	draw_string(f, Vector2(at.x - w * 0.5, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

func _scale_bar(f: Font, pic: Rect2) -> void:
	var m := 100.0
	for v: float in [200.0, 500.0, 1000.0, 2000.0, 5000.0, 10000.0]:
		if v * scale_px < 190.0:
			m = v
	var at := Vector2(24, pic.end.y - 20)
	draw_line(at, at + Vector2(m * scale_px, 0), TEXT, 3.0)
	draw_string(f, at + Vector2(0, -8), "%d km" % int(m / 1000.0) if m >= 1000.0 else "%d m" % int(m), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, TEXT)
	draw_string(f, Vector2(24, 40), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, TEXT)
	draw_line(Vector2(31, 74), Vector2(31, 48), TEXT, 3.0)
	draw_line(Vector2(31, 46), Vector2(25, 55), TEXT, 3.0)
	draw_line(Vector2(31, 46), Vector2(37, 55), TEXT, 3.0)

func _side(f: Font) -> void:
	var x := size.x - SIDE_W
	var w := SIDE_W - 32.0
	draw_rect(Rect2(x, 0, SIDE_W, size.y - FOOT_H), PANEL)
	draw_line(Vector2(x, 0), Vector2(x, size.y - FOOT_H), LINE, 1.0)
	draw_string(f, Vector2(x + 16, 38), "MAP", HORIZONTAL_ALIGNMENT_LEFT, w, 22, GOLD)
	for j in ROWS:
		var i := top + j
		if i >= places.size():
			break
		var p: Dictionary = places[i]
		var y := 62.0 + j * 30.0
		if i == pick:
			draw_rect(Rect2(x + 8, y, SIDE_W - 16, 28), PICK)
		draw_string(f, Vector2(x + 16, y + 20), p["name"], HORIZONTAL_ALIGNMENT_LEFT, w - 62, 14, GOLD if p["order"] else TEXT)
		draw_string(f, Vector2(x + 16 + w - 60, y + 20), "%.1f km" % (pos.distance_to(p["at"]) / 1000.0), HORIZONTAL_ALIGNMENT_RIGHT, 60, 13, DIM)
	var y := size.y - FOOT_H - 128.0
	draw_line(Vector2(x + 16, y), Vector2(x + SIDE_W - 16, y), LINE, 1.0)
	var head := "GPS: %s" % String(goal.get("name", "-")).capitalize()
	var note := "Your order" if waypoint.is_empty() else "Your own destination"
	if not spot.is_empty() and chose != "set":
		head = spot["name"]
		note = String(spot["note"])
		if plan.get("ok", false):
			note += "\n%.1f km by road, about %d min\nEnter: lead me there" % [float(plan["m"]) / 1000.0, maxi(1, roundi(float(plan["s"]) / 60.0))]
		else:
			note += "\nNo legal way there from here"
	draw_string(f, Vector2(x + 16, y + 26), head, HORIZONTAL_ALIGNMENT_LEFT, w, 16, TEXT)
	draw_multiline_string(f, Vector2(x + 16, y + 48), message if message != "" else note, HORIZONTAL_ALIGNMENT_LEFT, w, 14, 4, GOLD if message != "" else DIM)
