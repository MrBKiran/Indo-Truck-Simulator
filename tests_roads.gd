extends SceneTree
# Road quality and map screen tests on the 30 km map: nothing stands on a road, no road is buried, junctions are paved
# without gaps, walls leave the lanes free, streets stay out of the routes, and the map screen leads the GPS. Headless:
#   Godot_v4.8-stable_win64_console.exe --headless --path <project> --script res://tests_roads.gd

const RoadMap = preload("res://core/road_map.gd")
const RoadMesh = preload("res://core/road_mesh.gd")
const Junctions = preload("res://core/junctions.gd")
const TownModels = preload("res://core/town_models.gd")
const TrafficModels = preload("res://core/traffic_models.gd")
const TrafficView = preload("res://core/traffic_view.gd")
const Vehicle = preload("res://core/vehicle.gd")

var failures := 0
var checks := 0
var map: RoadMap

func check(ok: bool, title: String) -> void:
	checks += 1
	if ok:
		print("PASS ", title)
	else:
		failures += 1
		printerr("FAIL ", title)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	map = RoadMap.new()
	if not map.load_map(RoadMap.LONG_DIR):
		check(false, "the 30 km map loads: " + map.error)
	else:
		test_clear()
		test_ground()
		test_streets()
		test_cells()
		test_vehicles()
		await test_map_screen()
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

# How far p is inside the paved part of the nearest road (negative = that far outside).
func inside(p: Vector2) -> float:
	var best := -99.0
	for code in Junctions.near_codes(map, p.x, p.y):
		@warning_ignore("integer_division")
		var e: Dictionary = map.edges[code / RoadMap.SEG_MUL]
		var a: Vector3 = e["pts"][code % RoadMap.SEG_MUL]
		var b: Vector3 = e["pts"][code % RoadMap.SEG_MUL + 1]
		var c := Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.z), Vector2(b.x, b.z))
		best = maxf(best, minf(float(e["pl"]), float(e["pr"])) - c.distance_to(p))
	return best

func test_clear() -> void:
	var bad := {"poles": 0, "signs": 0, "pylons": 0}
	var n := {"poles": 0, "signs": 0, "pylons": 0}
	for kind: String in n:
		var list = {"poles": map.poles, "signs": map.signs, "pylons": map.pylon_at}[kind]
		for it in list:
			var p: Vector3 = it if it is Vector3 else Vector3(float(it["pos"][0]), 0, float(it["pos"][2]))
			n[kind] += 1
			if inside(Vector2(p.x, p.z)) > 0.0:
				bad[kind] += 1
	check(n["poles"] > 1000 and bad["poles"] == 0, "CLR 01 no electricity pole stands on a road (%d of %d)" % [bad["poles"], n["poles"]])
	check(n["signs"] > 50 and bad["signs"] == 0, "CLR 02 no sign stands on a road (%d of %d)" % [bad["signs"], n["signs"]])
	check(n["pylons"] > 100 and bad["pylons"] == 0, "CLR 03 no high-voltage tower stands on a road (%d of %d)" % [bad["pylons"], n["pylons"]])

func test_ground() -> void:
	var under := 0
	var n := 0
	for ei in map.edges.size():
		var e: Dictionary = map.edges[ei]
		var pts: PackedVector3Array = e["pts"]
		for i in pts.size():
			if map.on_bridge(ei, mini(i, pts.size() - 2)):
				continue
			var t := map.tangent_at(ei, i, true)
			for f: float in [-1.0, 0.0, 1.0]:
				var w := f * float(e["pl"])
				n += 1
				if map.terrain_h(pts[i].x + t.y * w, pts[i].z - t.x * w) > pts[i].y + float(Junctions.LIFT[e["kind"]]) - 0.02:
					under += 1
	check(n > 100000 and under == 0, "GND 01 no road is covered by soil (%d of %d points)" % [under, n])

func test_streets() -> void:
	var n := 0
	var routed := 0
	var one_way := 0
	var wrong := 0
	for ei in map.edges.size():
		var e: Dictionary = map.edges[ei]
		if e["kind"] == "street":
			n += 1
			for node in [e["from"], e["to"]]:
				if ei in (map.adj.get(node, []) as Array):
					routed += 1
		elif String(e.get("mark", "")) == "one_way":
			one_way += 1
			wrong += 0 if bool(e["oneway"]) else 1
	check(n > 400 and routed == 0, "STR 01 %d residential streets are drawn and none is on a route" % n)
	check(one_way > 0 and wrong == 0, "STR 02 one-way markings are only on the %d one-way roads" % one_way)

# Builds a spread of cells as the game does and looks at the finished meshes.
func test_cells() -> void:
	var keys: Array = map.fork_cells.keys()
	keys.sort()
	var flipped := 0
	var tris := 0
	var holes := 0
	var points := 0
	var first_hole := ""
	var blocked := 0
	var walls := 0
	var first_block := ""
	for k in range(0, keys.size(), maxi(1, ceili(keys.size() / 16.0))):
		var key: Vector2i = keys[k]
		var cell := RoadMesh.build_cell(map, key.x, key.y)
		var grid := {}                                          # 2 m squares -> road triangles over them
		for name: String in cell["soups"]:
			if name != "junction" and not name.begins_with("road|"):
				continue
			var s = cell["soups"][name]
			for q in range(0, s.i.size(), 3):
				var a: Vector3 = s.v[s.i[q]]
				var b: Vector3 = s.v[s.i[q + 1]]
				var c: Vector3 = s.v[s.i[q + 2]]
				var up := (b - a).cross(c - a).y
				if name == "junction" and absf(up) > 0.0001:
					tris += 1
					flipped += 1 if up > 0.0 else 0
				var lo := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z)))
				var hi := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z)))
				for x in range(floori(lo.x * 0.5), floori(hi.x * 0.5) + 1):
					for z in range(floori(lo.y * 0.5), floori(hi.y * 0.5) + 1):
						var g := Vector2i(x, z)
						if not grid.has(g):
							grid[g] = []
						grid[g].append([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)])
		var box := Rect2(Vector2(key) * map.cell_m, Vector2.ONE * map.cell_m).grow(-8.0)      # pieces at the border belong to the next cell
		var obbs: Array = cell["obbs"]
		for o: Dictionary in obbs:
			if String(o["id"]).begins_with("wall|"):
				walls += 1
		for code in map.seg_cells[key]:
			@warning_ignore("integer_division")
			var ei: int = code / RoadMap.SEG_MUL
			var e: Dictionary = map.edges[ei]
			var a: Vector3 = e["pts"][code % RoadMap.SEG_MUL]
			var b: Vector3 = e["pts"][code % RoadMap.SEG_MUL + 1]
			var m := Vector2(a.x + b.x, a.z + b.z) * 0.5
			var t := Vector2(b.x - a.x, b.z - a.z).normalized()
			for f: float in [-0.9, -0.47, 0.07, 0.43, 0.9]:
				var p := m + Vector2(t.y, -t.x) * f * float(e["pl"])
				if not box.has_point(p):
					continue
				points += 1
				var found := false
				for tri: Array in grid.get(Vector2i(floori(p.x * 0.5), floori(p.y * 0.5)), []):
					if Geometry2D.point_is_inside_triangle(p, tri[0], tri[1], tri[2]):
						found = true
						break
				if not found:
					holes += 1
					if first_hole == "":
						first_hole = "%s at %.0f, %.0f" % [e["id"], p.x, p.y]
			for o: Dictionary in obbs:                           # a truck in the middle of the lane must fit past every wall
				if not String(o["id"]).begins_with("wall|") or a.y > float(o["y1"]) or a.y + 3.0 < float(o["y0"]):
					continue
				var d := m - Vector2(float(o["cx"]), float(o["cz"]))
				var ax := Vector2(-sin(float(o["yaw"])), -cos(float(o["yaw"])))
				var l := Vector2(absf(d.dot(ax)) - float(o["hx"]), absf(d.dot(Vector2(-ax.y, ax.x))) - float(o["hz"]))
				if maxf(l.x, l.y) < 0.4:
					blocked += 1
					if first_block == "":
						first_block = "%s on %s at %.0f, %.0f" % [o["id"], e["id"], m.x, m.y]
	check(tris > 5000 and flipped == 0, "JCT 01 all %d junction triangles face up (%d do not)" % [tris, flipped])
	check(points > 3000 and holes == 0, "JCT 02 no gap in the paving at the junctions (%d of %d points) %s" % [holes, points, first_hole])
	check(walls > 0 and blocked == 0, "JCT 03 none of %d wall pieces stands in a road (%d) %s" % [walls, blocked, first_block])
	check(map.islands.size() > 10, "JCT 04 the divided streets have their medians (%d)" % map.islands.size())

func test_vehicles() -> void:
	var whole := true
	var note := ""
	for kind: String in ["car", "suv", "van", "bike", "auto", "bus", "truck", "tractor"]:
		var box: AABB = (TrafficModels.build(kind, 0)["body"] as ArrayMesh).get_aabb()
		if box.position.y > 0.06 or box.position.y < -0.06 or box.size.y < 1.0 or box.size.z < 1.6 or absf(box.get_center().x) > 0.12:
			whole = false
			note += "%s %s " % [kind, box]
	check(whole, "VEH 01 every traffic vehicle is whole, centred and stands on its wheels %s" % note)
	var bike := TownModels.parked_bike(0).get_aabb()
	check(absf(bike.position.y) < 0.06 and bike.size.y < 1.3 and bike.size.z > 1.7, "VEH 02 a parked motorcycle is whole and has no rider (%.2f m high)" % bike.size.y)

func key(r, code: int) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	r.handle_event(e)

func click(r, at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.position = at
	e.pressed = true
	r.map_panel._gui_input(e)

func test_map_screen() -> void:
	var r = load("res://road.tscn").instantiate()
	r.save_path = "user://test_roads_save.json"                 # never touch a player's real save
	r.auto_path = "user://test_roads_auto.json"
	root.add_child(r)
	r.set_physics_process(false)
	r.set_process(false)
	await process_frame
	r.refresh(0.0)
	var p = r.map_panel
	var job_text: String = r.gps_info["text"]
	key(r, KEY_M)
	check(p.visible and p.places.size() > 15 and r.waypoint.is_empty(), "MAP 01 M opens the map with %d places" % p.places.size())
	var at: Vector2 = r.veh.pos
	var minutes: float = r.job.clock.minutes
	r.veh.speed = 10.0
	r.veh.parked = false
	for i in 30:
		r._physics_process(1.0 / 60.0)
	check(r.veh.pos == at and r.job.clock.minutes == minutes, "MAP 02 the truck and the clock stand still while it is open")
	r.veh.speed = 0.0
	var c0: Vector2 = p.centre
	var s0: float = p.scale_px
	key(r, KEY_D)
	key(r, KEY_EQUAL)
	check(p.centre.x > c0.x and p.scale_px > s0, "MAP 03 the keys move and zoom it")
	var under: Vector2 = p.to_map(Vector2(200, 300))
	click(r, Vector2(200, 300), MOUSE_BUTTON_WHEEL_UP)
	check(under.distance_to(p.to_map(Vector2(200, 300))) < 0.01, "MAP 04 the wheel zooms about the mouse pointer")
	for i in 60:
		key(r, KEY_MINUS)
	var out := true
	p.centre = Vector2(p.lines[0][1].get_center())
	check(p.scale_px <= p.least * 1.001 and out, "MAP 05 zooming out stops at the whole map")
	var ok := 0
	var towns := 0
	var lost := ""
	for i in p.places.size():
		p.choose(p.places[i], i)
		ok += 1 if p.plan["ok"] and p.plan["m"] >= 0.0 and p.plan["s"] >= 0.0 else 0
		if not p.plan["ok"]:
			lost += "%s %s; " % [p.places[i]["name"], r.map.edges[int(p.places[i]["goal"]["edge"])]["id"]]
		towns += 1 if p.places[i]["kind"] == "town" else 0
	check(ok == p.places.size() and towns >= 10, "MAP 06 there is a legal route to every place (%d of %d, %d towns) %s" % [ok, p.places.size(), towns, lost])
	var row := -1
	for i in p.places.size():
		if p.places[i]["kind"] == "fuel":
			row = i
	p.choose(p.places[row], row)
	var km: float = p.plan["m"]
	key(r, KEY_ENTER)
	check(not r.waypoint.is_empty(), "MAP 07 Enter hands the place to the GPS")
	key(r, KEY_M)
	r.gps_t = 0.0
	r.refresh(0.0)
	check(not p.visible and bool(r.gps_info["ok"]) and absf(float(r.gps_info["dist_m"]) - km) < 5.0, "MAP 08 the GPS leads there with the same distance (%.0f and %.0f m)" % [km, r.gps_info["dist_m"]])
	key(r, KEY_M)
	key(r, KEY_BACKSPACE)
	key(r, KEY_M)
	r.gps_t = 0.0
	r.refresh(0.0)
	check(r.waypoint.is_empty() and r.gps_info["text"] == job_text, "MAP 09 Backspace returns to the order (%s)" % r.gps_info["text"])
	key(r, KEY_M)
	p.scale_px = 0.5
	var ei: int = r.map.edge_by_id["nb_01"]
	var mid: Vector3 = r.map.edges[ei]["pts"][r.map.edges[ei]["pts"].size() / 2]
	p.centre = Vector2(mid.x, mid.z)
	p.places.clear()
	click(r, p.to_screen(Vector2(mid.x, mid.z)))
	check(p.spot.get("kind", "") == "spot" and (p.spot["at"] as Vector2).distance_to(Vector2(mid.x, mid.z)) < 2.0 and p.plan["ok"], "MAP 10 a click on a road chooses that spot")
	click(r, p.to_screen(Vector2(mid.x + 700.0, mid.z + 100.0)))
	check(p.message != "", "MAP 11 a click far from a road says what to do")
	p.message = ""
	key(r, KEY_ENTER)
	key(r, KEY_ESCAPE)
	check(not p.visible and not r.waypoint.is_empty() and r.is_inside_tree(), "MAP 12 Esc closes the map, not the game")
	r.veh.pos = r.waypoint["at"]
	r.apply_ground()
	r.gps_t = 0.0
	r.refresh(0.0)
	check(r.waypoint.is_empty(), "MAP 13 on arrival the GPS follows the order again")
	key(r, KEY_E)
	check(r.job.last_result.has("text"), "MAP 14 E asks for the change between employed and own truck")
	r.running = true
	key(r, KEY_M)
	check(not p.visible, "MAP 15 the map stays shut during a speed test")
	r.running = false
	r.queue_free()
	await process_frame
