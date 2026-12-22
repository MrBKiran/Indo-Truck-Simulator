extends SceneTree
# Phase 2 tests: the compiled NH 48 pilot map, ground and routing queries, geometry, collision, driving in both
# directions, streaming and the road scene. Headless: run with
#   Godot_v4.8-stable_win64_console.exe --headless --path <project> --script res://tests_phase2.gd
# Pure data and physics only. The headless renderer cannot read meshes back, so what the road LOOKS like and how fast
# it draws are checked by tools/road_shot.gd and tools/road_bench.gd on a real display.

const RoadMap = preload("res://core/road_map.gd")
const RoadMesh = preload("res://core/road_mesh.gd")
const RoadMat = preload("res://core/road_mat.gd")
const RoadGround = preload("res://core/road_ground.gd")
const RoadStream = preload("res://core/road_stream.gd")
const Autodrive = preload("res://core/autodrive.gd")
const Vehicle = preload("res://core/vehicle.gd")
const Spec = preload("res://core/vehicle_spec.gd")
const Collision = preload("res://core/collision.gd")
const Controls = preload("res://core/controls.gd")

const DT := 1.0 / 60.0
const TAMPER_DIR := "user://tamper_test/"

var failures := 0
var checks := 0
var map: RoadMap
var world := Collision.new()
var cells := {}                    # Vector2i -> RoadMesh.build_cell result, filled by test_mesher
var crossing := {}                 # the place where a road passes under a carriageway bridge, found by test_ground

func check(ok: bool, title: String) -> void:
	checks += 1
	if ok:
		print("PASS ", title)
	else:
		failures += 1
		printerr("FAIL ", title)

func near(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	map = RoadMap.new()
	map.load_map()
	test_data()
	if map.ok:
		test_tamper()
		test_ground()
		test_router()
		test_mesher()
		test_collision()
		test_driving()
		test_hazards()
		await test_streaming()
		await test_scene()
	print(checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)

# ---------------------------------------------------------------- helpers
func ei(id: String) -> int:
	return int(map.edge_by_id.get(id, -1))

func plan_of(via: Array) -> Dictionary:
	var r := map.route_via(via)
	return map.drive_plan(r["steps"]) if r["ok"] else {}

# The part of a plan between s0 and s1 metres from its start, as a plan of its own.
func slice_plan(plan: Dictionary, s0: float, s1: float) -> Dictionary:
	var src: PackedVector3Array = plan["pts"]
	var pts := PackedVector3Array()
	var kmh := PackedFloat32Array()
	var edge := PackedInt32Array()
	var fwd := PackedByteArray()
	var acc := 0.0
	for i in src.size():
		if i > 0:
			acc += Vector2(src[i].x - src[i - 1].x, src[i].z - src[i - 1].z).length()
		if acc >= s0 and acc <= s1:
			pts.append(src[i])
			kmh.append(plan["kmh"][i])
			edge.append(plan["edge"][i])
			fwd.append(plan["fwd"][i])
	return {"pts": pts, "kmh": kmh, "edge": edge, "fwd": fwd}

func new_truck(cargo := 0) -> Vehicle:
	var v := Vehicle.new(Spec.load_default("rigid_4x2_unbranded"))
	v.cargo_kg = cargo
	v.world = world
	return v

# Drives a plan with the autopilot on the real map and collision world; returns what happened.
func run_plan(plan: Dictionary, cargo := 0, max_s := 600.0, stop := true) -> Dictionary:
	var v := new_truck(cargo)
	var pts: PackedVector3Array = plan["pts"]
	var h := Vector2(pts[1].x - pts[0].x, pts[1].z - pts[0].z).normalized()
	RoadGround.place(map, v, pts[0], h)
	var ap := Autodrive.new()
	ap.start(v, plan, stop)
	var t := 0.0
	var impacts: Array = []
	var off := 0
	var max_dy := 0.0
	var y_min := INF
	var y_max := -INF
	var prev_y := pts[0].y
	while not ap.done and t < max_s:
		var c := ap.command()
		v.step(DT, c["throttle"], c["brake"], c["steer"])
		var g := RoadGround.apply(map, v, false, 25.0)
		if not bool(g["road"]):
			off += 1
		max_dy = maxf(max_dy, absf(float(g["y"]) - prev_y))
		prev_y = float(g["y"])
		y_min = minf(y_min, prev_y)
		y_max = maxf(y_max, prev_y)
		for e in v.drain_events():
			if e["kind"] == "impact":
				impacts.append(String(e["id"]))
		t += DT
	return {"done": ap.done, "t": t, "max_cross": ap.max_cross, "impacts": impacts, "off": off, "max_dy": max_dy,
		"y_min": y_min, "y_max": y_max, "len": ap.length(), "v": v}

func all_cell_keys() -> Array:
	var d := {}
	for k in map.seg_cells:
		d[k] = true
	for k in map.content:
		d[k] = true
	return d.keys()

# Point on an edge's centreline `s` metres from its start.
func point_on_edge(e: Dictionary, s: float) -> Vector3:
	var pts: PackedVector3Array = e["pts"]
	var cum: PackedFloat32Array = e["cum"]
	for i in pts.size() - 1:
		if cum[i + 1] >= s:
			var l := maxf(cum[i + 1] - cum[i], 0.0001)
			return pts[i].lerp(pts[i + 1], clampf((s - cum[i]) / l, 0.0, 1.0))
	return pts[pts.size() - 1]

# Steepest gradient of an edge measured over windows of `win` metres (single segments are only centimetre-accurate).
func steepest(e: Dictionary, win: float) -> Dictionary:
	var pts: PackedVector3Array = e["pts"]
	var cum: PackedFloat32Array = e["cum"]
	var best := 0.0
	var at := pts[0]
	var dir := Vector2(0, -1)
	var j := 0
	for i in pts.size():
		j = maxi(j, i)
		while j < pts.size() - 1 and cum[j] - cum[i] < win:
			j += 1
		var run := cum[j] - cum[i]
		if run < win * 0.9:
			break
		var g := absf(pts[j].y - pts[i].y) / run
		if g > best:
			best = g
			# the middle of the window, on the line between its ends, and the way that line runs (x, z)
			at = (pts[i] + pts[j]) * 0.5
			dir = Vector2(pts[j].x - pts[i].x, pts[j].z - pts[i].z).normalized()
	return {"grade": best, "at": at, "dir": dir}

# Finds where a road other than the carriageways passes under a carriageway bridge.
func find_crossing() -> Dictionary:
	var best := {}
	var best_d := 4.0
	for ci in map.edges.size():
		var ce: Dictionary = map.edges[ci]
		if ce["kind"] != "carriageway":
			continue
		for br in ce["bridges"]:
			var s := float(br[0])
			while s <= float(br[1]):
				var q := point_on_edge(ce, s)
				for ui in map.edges.size():
					var ue: Dictionary = map.edges[ui]
					if ue["kind"] == "carriageway":
						continue
					var up: PackedVector3Array = ue["pts"]
					var ucum: PackedFloat32Array = ue["cum"]
					for k in up.size() - 1:
						if minf(up[k].y, up[k + 1].y) > q.y - 3.0:
							continue
						var a := Vector2(up[k].x, up[k].z)
						var b := Vector2(up[k + 1].x, up[k + 1].z)
						var ab := b - a
						var l2 := maxf(ab.length_squared(), 0.000001)
						var t := clampf((Vector2(q.x, q.z) - a).dot(ab) / l2, 0.0, 1.0)
						var d := (a + ab * t).distance_to(Vector2(q.x, q.z))
						if d < best_d:
							best_d = d
							best = {"deck_edge": ci, "deck_y": q.y, "deck_s": s, "edge": ui, "s": ucum[k] + t * (ucum[k + 1] - ucum[k]),
								"x": (a + ab * t).x, "z": (a + ab * t).y, "y": lerpf(up[k].y, up[k + 1].y, t), "dist": d}
				s += 2.0
	return best

# ---------------------------------------------------------------- the data
func test_data() -> void:
	check(map.ok, "the compiled map loads and matches the digest in its manifest (%s)" % map.error)
	if not map.ok:
		return
	var bad := map.validate()
	check(bad.is_empty(), "map data contract holds %s" % str(bad))
	check(map.edges.size() >= 30 and map.nodes.size() >= 25, "the graph has %d edges and %d nodes" % [map.edges.size(), map.nodes.size()])
	var man: Dictionary = map.manifest
	check(String(man["files"]["map.json"]["sha256"]).length() == 64, "manifest records a SHA-256 for map.json")
	check(String(man["attribution"]).contains("OpenStreetMap contributors"), "manifest carries the OpenStreetMap attribution")
	check(String(man["licences"]["osm"]).contains("Open Database Licence") and String(man["licences"]["srtm"]).contains("SRTM"), "manifest names the ODbL and SRTM licences")
	check(String(man["sources"]["osm"]["sha256"]).length() == 64 and String(man["sources"]["dem"]["sha256"]).length() == 64, "manifest records the digests of both source downloads")
	check(String(man["review"]["status"]) == "unreviewed", "manifest says plainly that nobody has reviewed the road (status: %s)" % man["review"]["status"])
	check(map.credits.contains("OpenStreetMap contributors") and map.credits.contains("SRTM"), "credits.txt names OpenStreetMap contributors and SRTM")
	check(map.t_nx == 126 and map.t_nz == 426 and near(map.t_step, 10.0, 0.001), "terrain grid is 126 x 426 at 10 m")
	var lo := INF
	var hi := -INF
	var finite := true
	for h in map.t_h:
		finite = finite and is_finite(h)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	check(finite and lo > 400.0 and hi < 1100.0, "terrain heights are finite and plausible (%.0f to %.0f m)" % [lo, hi])
	# Heights agree where two edges meet.
	var ends := {}
	for e in map.edges:
		var pts: PackedVector3Array = e["pts"]
		for pair in [[e["from"], pts[0].y], [e["to"], pts[pts.size() - 1].y]]:
			var arr: Array = ends.get(pair[0], [])
			arr.append(float(pair[1]))
			ends[pair[0]] = arr
	var worst := 0.0
	for id in ends:
		var arr: Array = ends[id]
		worst = maxf(worst, arr.max() - arr.min())
	check(worst <= 0.7, "edges that meet at a node agree on its height within 0.7 m (worst %.2f m)" % worst)
	var texts := ""
	for s in map.signs:
		for ln in s["lines"]:
			texts += String(ln) + " "
	check(texts.contains("CHITRADURGA") and texts.contains("TUMAKURU") and texts.contains("RAAHI DHABA") and texts.contains("80"), "signs name both directions, the dhaba and the game speed")
	var names_ok := true
	for b in map.buildings:
		names_ok = names_ok and not b.has("name")
	check(names_ok, "no building carries a real business name from OpenStreetMap")
	check(map.facility.get("fictional", false) == true and String(map.facility["name"]) == "RAAHI DHABA", "the dhaba is marked fictional")
	var bridges := 0
	for e in map.edges:
		bridges += (e["bridges"] as Array).size()
	check(bridges >= 2, "the main carriageways have bridge spans (%d)" % bridges)

# A copy of the map with one byte added must be refused, not half-loaded.
func test_tamper() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TAMPER_DIR))
	var bytes := FileAccess.get_file_as_bytes(RoadMap.DIR + "map.json")
	bytes.append(32)
	var f := FileAccess.open(TAMPER_DIR + "map.json", FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	var g := FileAccess.open(TAMPER_DIR + "manifest.json", FileAccess.WRITE)
	g.store_buffer(FileAccess.get_file_as_bytes(RoadMap.DIR + "manifest.json"))
	g.close()
	var m2 := RoadMap.new()
	check(not m2.load_map(TAMPER_DIR) and not m2.ok and m2.error.contains("digest"), "a map file with one extra byte is refused (%s)" % m2.error)
	check(m2.validate().size() == 1, "an unloaded map reports itself as not loaded")
	var m3 := RoadMap.new()
	check(not m3.load_map("user://no_such_map/") and m3.error != "", "a missing map is reported, not a crash (%s)" % m3.error)
	for nm in ["map.json", "manifest.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TAMPER_DIR + nm))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TAMPER_DIR))

# ---------------------------------------------------------------- ground and surfaces
func test_ground() -> void:
	var nb := ei("nb_00")
	var pts: PackedVector3Array = map.edges[nb]["pts"]
	var p := pts[pts.size() / 2]
	var s := map.surface(p.x, p.z, p.y)
	check(bool(s["road"]) and int(s["edge"]) == nb and near(float(s["y"]), p.y, 0.01), "a point on the northbound carriageway is road, at the road's height")
	var fx := map.t_x0 + 30.0
	var fz := map.t_z0 + 2000.0
	var off := map.surface(fx, fz)
	check(not bool(off["road"]) and near(float(off["y"]), map.terrain_h(fx, fz), 0.001), "a point in the fields is ground, at the terrain height")
	# Left-hand traffic: the northbound carriageway lies west of the southbound one.
	var west_of := 0
	var tried := 0
	for id in ["nb_01", "nb_02", "nb_03"]:
		var np: PackedVector3Array = map.edges[ei(id)]["pts"]
		var q := np[np.size() / 2]
		var best := INF
		var sbx := 0.0
		for sid in ["sb_00", "sb_01"]:
			for v in map.edges[ei(sid)]["pts"] as PackedVector3Array:
				if absf(v.z - q.z) < best:
					best = absf(v.z - q.z)
					sbx = v.x
		if best < 6.0:
			tried += 1
			west_of += 1 if q.x < sbx else 0
	check(tried >= 2 and west_of == tried, "northbound carriageway is west of the southbound one at %d of %d places (left-hand traffic)" % [west_of, tried])
	var plan := plan_of(["nb_in", "nb_out"])
	var first: Vector3 = (plan["pts"] as PackedVector3Array)[0]
	var cl: Vector3 = (map.edges[nb]["pts"] as PackedVector3Array)[0]
	check(near(Vector2(first.x - cl.x, first.z - cl.z).length(), 3.5, 0.1), "the lane the driver follows is 3.5 m from the carriageway centre")
	# Overpass: the deck and the road beneath it stay separate surfaces.
	crossing = find_crossing()
	check(not crossing.is_empty() and float(crossing["deck_y"]) - float(crossing["y"]) > 5.0,
		"a road passes under a carriageway bridge (%s under %s, %.1f m clear, %.1f m off the centre line)" % [
			map.edges[crossing["edge"]]["id"] if not crossing.is_empty() else "none", map.edges[crossing["deck_edge"]]["id"] if not crossing.is_empty() else "none",
			float(crossing["deck_y"]) - float(crossing["y"]) if not crossing.is_empty() else 0.0, float(crossing["dist"]) if not crossing.is_empty() else 0.0])
	if not crossing.is_empty():
		var low := map.surface(crossing["x"], crossing["z"], crossing["y"])
		var high := map.surface(crossing["x"], crossing["z"], crossing["deck_y"])
		var none := map.surface(crossing["x"], crossing["z"])
		check(int(low["edge"]) == int(crossing["edge"]) and near(float(low["y"]), float(crossing["y"]), 0.3), "with the truck at road level, the surface under the bridge is the lower road")
		check(int(high["edge"]) == int(crossing["deck_edge"]) and near(float(high["y"]), float(crossing["deck_y"]), 0.5), "with the truck on the deck, the surface is the deck, %.1f m above the road below" % (float(high["y"]) - float(low["y"])))
		check(float(none["y"]) >= float(high["y"]) - 0.5, "with no height reference the highest surface wins")
		var ue: Dictionary = map.edges[crossing["edge"]]
		var up: PackedVector3Array = ue["pts"]
		var c2 := Vector2(crossing["x"], crossing["z"])
		var ends_far := Vector2(up[0].x, up[0].z).distance_to(c2) > 5.0 and Vector2(up[up.size() - 1].x, up[up.size() - 1].z).distance_to(c2) > 5.0
		var node_near := false
		for id in map.nodes:
			var np3: Vector3 = map.nodes[id]
			if Vector2(np3.x, np3.z).distance_to(c2) < 8.0:
				node_near = true
		check(ends_far and not node_near, "no graph node lies at the crossing: the two roads cannot be joined there")
	# Gradients stay within the game limit; the slope under a truck flips sign when it faces the other way.
	var worst := 0.0
	var steep := 0.0
	var at := Vector3.ZERO
	var run_dir := Vector2(0, -1)
	for e in map.edges:
		if e["kind"] != "carriageway":
			continue
		var r := steepest(e, 30.0)
		worst = maxf(worst, float(r["grade"]))
		# The truck is only 5 m between axles, so it is put where the road is steepest over 5 m, not at the middle of
		# the steepest 30 m (which can be a flat stretch just before the slope starts).
		var r5 := steepest(e, 5.0)
		if float(r5["grade"]) > steep:
			steep = float(r5["grade"])
			at = r5["at"]
			run_dir = r5["dir"]
	check(worst <= float(map.rules["max_grade_main"]) + 0.002, "carriageway gradient over 30 m stays within the game limit of %.1f %% (worst %.2f %%)" % [float(map.rules["max_grade_main"]) * 100.0, worst * 100.0])
	var tr := new_truck()
	tr.pos = Vector2(at.x, at.z)
	tr.ref_y = at.y                    # a truck that is on the road knows its height; without one the highest strip wins
	tr.yaw = atan2(-run_dir.x, -run_dir.y)          # facing along the road there (forward is (-sin yaw, -cos yaw))
	var gn := RoadGround.sample(map, tr)
	tr.yaw += PI
	var gs := RoadGround.sample(map, tr)
	check(bool(gn["road"]) and bool(gs["road"]) and signf(float(gn["grade"])) == -signf(float(gs["grade"])) and absf(float(gn["grade"])) > 0.0002,
		"the slope under the truck flips sign when it faces the other way (%+.2f %% and %+.2f %%)" % [tan(float(gn["grade"])) * 100.0, tan(float(gs["grade"])) * 100.0])

# ---------------------------------------------------------------- routing
func steps_connected(steps: Array) -> bool:
	var at := ""
	for s in steps:
		var e: Dictionary = map.edges[s["e"]]
		var a: String = e["from"] if s["fwd"] else e["to"]
		var b: String = e["to"] if s["fwd"] else e["from"]
		if at != "" and a != at:
			return false
		at = b
	return true

func one_way_ok(steps: Array) -> bool:
	for s in steps:
		if bool(map.edges[s["e"]]["oneway"]) and not s["fwd"]:
			return false
	return true

func only_prefix(steps: Array, prefix: String) -> bool:
	for s in steps:
		if not String(map.edges[s["e"]]["id"]).begins_with(prefix):
			return false
	return true

func test_router() -> void:
	var rn := map.route("nb_in", "nb_out")
	var rs := map.route("sb_in", "sb_out")
	check(rn["ok"] and only_prefix(rn["steps"], "nb_") and near(float(rn["length"]), 3650.0, 60.0), "northbound: the route stays on its own carriageway, %.0f m" % float(rn["length"]))
	check(rs["ok"] and only_prefix(rs["steps"], "sb_") and near(float(rs["length"]), 3650.0, 60.0), "southbound: the route stays on its own carriageway, %.0f m" % float(rs["length"]))
	check(steps_connected(rn["steps"]) and steps_connected(rs["steps"]), "route steps join end to start")
	var turn_n := map.route("nb_out", "sb_in")
	var turn_s := map.route("sb_out", "nb_in")
	check(turn_n["ok"] and turn_n["steps"].size() == 1 and map.edges[turn_n["steps"][0]["e"]]["id"] == "turn_n", "at the north end the only way to the other carriageway is the turn-around loop")
	check(turn_s["ok"] and turn_s["steps"].size() == 1 and map.edges[turn_s["steps"][0]["e"]]["id"] == "turn_s", "at the south end the only way to the other carriageway is the turn-around loop")
	var cross := map.route("nb_in", "sb_out")
	check(cross["ok"] and near(float(cross["length"]), float(rn["length"]) + float(turn_n["length"]) + float(rs["length"]), 1.0), "northbound start to southbound end takes the long way round (%.0f m), never across the median" % float(cross["length"]))
	var all_legal := true
	for pair in [["nb_in", "sb_out"], ["sb_in", "nb_out"], ["nb_in", "F1_out"], ["sb_in", "F1_in"], ["nb_out", "sb_out"], ["sb_out", "nb_out"], ["F1_out", "nb_out"], ["F1_out", "sb_out"]]:
		var r := map.route(pair[0], pair[1])
		all_legal = all_legal and r["ok"] and one_way_ok(r["steps"]) and steps_connected(r["steps"])
	check(all_legal, "every route found is connected and uses one-way edges only the right way")
	var near_exit := map.route("nb_in", "F1_in")
	var ids: Array = []
	for s in near_exit["steps"]:
		ids.append(String(map.edges[s["e"]]["id"]))
	check(near_exit["ok"] and ids.has("w1350031321_29") and near_exit["length"] > 1900.0 and near_exit["length"] < 2200.0, "the dhaba is reached from the carriageway by the slip road, %.0f m from the start" % float(near_exit["length"]))
	var thru := plan_of(["nb_in", "F1_in", "F1_a0", "F1_a1", "F1_out", "nb_out"])
	check(not thru.is_empty() and (thru["pts"] as PackedVector3Array).size() > 100, "a trip through the dhaba (entry, aisle, exit) and back onto the highway has a route")
	# A missed turn: past the slip road, the router still finds a legal way to the dhaba.
	var missed := map.route_after(ei("nb_02"), true, "F1_in")
	check(missed["ok"] and one_way_ok(missed["steps"]) and steps_connected(missed["steps"]) and int(missed["steps"][0]["e"]) == ei("nb_02"), "after missing the slip road the router finds a legal way back (%.0f m)" % float(missed["length"]))
	# The router charges for hairpins: no turn on the way back is sharper than a truck can follow when a gentler one exists.
	var sharpest := 0.0
	var steps_m: Array = missed["steps"]
	for i in steps_m.size() - 1:
		sharpest = maxf(sharpest, map.turn_degrees(int(steps_m[i]["e"]), bool(steps_m[i]["fwd"]), int(steps_m[i + 1]["e"]), bool(steps_m[i + 1]["fwd"])))
	check(sharpest < map.HAIRPIN_FULL_DEG, "the way back after a missed turn has no hairpin (sharpest turn %.0f degrees, limit %.0f)" % [sharpest, map.HAIRPIN_FULL_DEG])
	# A straight continuation is free and a U-turn costs the full penalty.
	check(is_equal_approx(map._turn_cost(ei("nb_00"), true, ei("nb_01"), true), 0.0), "going straight on from one carriageway section to the next costs nothing")
	check(not map.route("no_such_node", "nb_out")["ok"] and not map.route("nb_in", "no_such_node")["ok"], "a place that does not exist gives no route")
	check(map.route("nb_in", "nb_in")["ok"] and map.route("nb_in", "nb_in")["steps"].is_empty(), "the route from a place to itself is empty")

# ---------------------------------------------------------------- geometry
func test_mesher() -> void:
	var keys := all_cell_keys()
	check(keys.size() >= 20, "the corridor spans %d cells of 250 m" % keys.size())
	var sizes_ok := true
	var indices_ok := true
	var finite_ok := true
	var up_ok := true
	var facing_ok := true
	var terrain_ok := true
	var road_tris := 0
	var n := roundi(map.cell_m / map.t_step)
	for k in keys:
		var r := RoadMesh.build_cell(map, k.x, k.y)
		cells[k] = r
		var soups: Dictionary = r["soups"]
		terrain_ok = terrain_ok and soups.has("terrain") and soups["terrain"].v.size() == (n + 1) * (n + 1) and soups["terrain"].i.size() == n * n * 6
		for nm in soups:
			var s: RoadMesh.Soup = soups[nm]
			sizes_ok = sizes_ok and s.v.size() == s.n.size() and s.v.size() == s.uv.size() and s.v.size() == s.c.size() and s.i.size() % 3 == 0
			for idx in s.i:
				indices_ok = indices_ok and idx >= 0 and idx < s.v.size()
			for v in s.v:
				finite_ok = finite_ok and is_finite(v.x) and is_finite(v.y) and is_finite(v.z)
			var is_surface: bool = nm in ["terrain", "bank"] or String(nm).begins_with("road|")
			for t in s.i.size() / 3:
				var a := s.v[s.i[3 * t]]
				var b := s.v[s.i[3 * t + 1]]
				var c := s.v[s.i[3 * t + 2]]
				var front := (c - a).cross(b - a)                  # Godot draws the clockwise side
				if is_surface:
					up_ok = up_ok and front.y >= -0.000001
					if String(nm).begins_with("road|"):
						road_tris += 1
				else:
					facing_ok = facing_ok and front.dot(s.n[s.i[3 * t]]) >= -0.000001
	check(sizes_ok and indices_ok and finite_ok, "every cell's arrays are consistent, indexed in range and finite")
	check(terrain_ok, "every cell has a full %d x %d terrain patch" % [n, n])
	check(up_ok, "terrain and road surfaces all face up (winding)")
	check(facing_ok, "barriers, parapets, decks and buildings face the way their normals say")
	var segs := 0
	for e in map.edges:
		segs += (e["pts"] as PackedVector3Array).size() - 1
	check(road_tris == segs * 2, "each of the %d road segments is built exactly once across cell borders (%d triangles)" % [segs, road_tris])
	# Terrain heights and normals agree along every shared cell border.
	var seam_ok := true
	var seams := 0
	for k in keys:
		for other: Vector2i in [Vector2i(k.x + 1, k.y), Vector2i(k.x, k.y + 1)]:
			if not cells.has(other):
				continue
			var a: RoadMesh.Soup = cells[k]["soups"]["terrain"]
			var b: RoadMesh.Soup = cells[other]["soups"]["terrain"]
			var east: bool = other.x != k.x
			for t in n + 1:
				var ia: int = (t * (n + 1) + n) if east else (n * (n + 1) + t)
				var ib: int = (t * (n + 1)) if east else t
				seams += 1
				seam_ok = seam_ok and a.v[ia].is_equal_approx(b.v[ib]) and a.n[ia].is_equal_approx(b.n[ib])
	check(seams > 100 and seam_ok, "terrain heights and normals match along %d shared border vertices (no cracks)" % seams)
	# Markings: the carriageway's edge lines, dashed lane lines and shoulder, from the real cross-section.
	var e0: Dictionary = map.edges[ei("nb_00")]
	var wl := float(e0["wl"])
	var wr := float(e0["wr"])
	var pl := float(e0["pl"])
	var pr := float(e0["pr"])
	var mk := String(e0["mark"])
	var px := func(lat: float) -> int: return int((lat + wr) / (wl + wr) * RoadMat.TEX_W)
	check(mk == "nh" and RoadMat.pixel(mk, wl, wr, pl, pr, px.call(pl - 0.25), 5) == RoadMat.PAINT and RoadMat.pixel(mk, wl, wr, pl, pr, px.call(-(pr - 0.25)), 5) == RoadMat.PAINT, "both edge lines of the carriageway are painted")
	check(RoadMat.pixel(mk, wl, wr, pl, pr, px.call(1.75), 4) == RoadMat.PAINT and RoadMat.pixel(mk, wl, wr, pl, pr, px.call(1.75), 40) == RoadMat.ASPHALT, "lane lines are dashed: paint in the dash, asphalt in the gap")
	check(RoadMat.pixel(mk, wl, wr, pl, pr, px.call(0.0), 5) == RoadMat.ASPHALT and RoadMat.pixel(mk, wl, wr, pl, pr, px.call(pl + 0.35), 5) == RoadMat.SHOULDER, "between the lines is asphalt and beyond the paved width is shoulder")
	var tex := RoadMat.make_texture(mk, wl, wr, pl, pr)
	check(tex.get_width() == RoadMat.TEX_W and tex.get_height() == RoadMat.TEX_H, "road marking texture is %d x %d" % [RoadMat.TEX_W, RoadMat.TEX_H])

# ---------------------------------------------------------------- collision world
func test_collision() -> void:
	var ids := {}
	var finite := true
	var count := 0
	for k in cells:
		for b in cells[k]["obbs"]:
			ids[b["id"]] = true
			count += 1
			finite = finite and is_finite(b["cx"]) and is_finite(b["cz"]) and b["hx"] > 0.0 and b["hz"] > 0.0 and is_finite(b["yaw"])
			world.add_obb(b["id"], b["cx"], b["cz"], b["hx"], b["hz"], b["yaw"], b["y0"], b["y1"])
	var kinds := {"par": 0, "med": 0, "bld": 0, "closure": 0, "wall": 0}
	for id in ids:
		kinds[String(id).split("|")[0]] += 1
	check(finite and ids.size() == count and world.boxes.size() == count, "%d collision boxes, ids unique, all finite" % count)
	var exp_par := 0
	for k in map.edges.size():
		var ep: PackedVector3Array = map.edges[k]["pts"]
		for si in ep.size() - 1:
			if map.on_bridge(k, si) and Vector2(ep[si + 1].x - ep[si].x, ep[si + 1].z - ep[si].z).length() > 0.01:
				exp_par += 2
	var exp_med := 0
	for i in map.median_pts.size() - 1:
		if Vector2(map.median_pts[i + 1].x - map.median_pts[i].x, map.median_pts[i + 1].z - map.median_pts[i].z).length() > 0.01:
			exp_med += 1
	check(kinds["par"] == exp_par and kinds["med"] == exp_med and kinds["bld"] == map.buildings.size() and kinds["closure"] == map.closures.size(),
		"boxes: %d parapet pieces, %d median pieces, %d buildings, %d road-end closures, as the map data calls for" % [kinds["par"], kinds["med"], kinds["bld"], kinds["closure"]])
	check(exp_par > 20 and exp_med > 300 and kinds["closure"] >= 1, "the map really has parapets, a median barrier and closed ends to collide with")
	# The grid broad phase must agree with a plain overlap test on random poses.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4848
	var disagree := 0
	var hits := 0
	var frees := 0
	var spec: Spec = Spec.load_default("rigid_4x2_unbranded")
	for i in 900:
		var c: Vector2
		var y := NAN
		if i % 2 == 0:
			var b: Dictionary = world.boxes[rng.randi() % world.boxes.size()]
			c = Vector2(float(b["cx"]) + rng.randf_range(-6.0, 6.0), float(b["cz"]) + rng.randf_range(-6.0, 6.0))
			if i % 4 == 0:
				var y0 := float(b["y0"])
				y = y0 + rng.randf_range(-8.0, 3.0)
		else:
			var e: Dictionary = map.edges[rng.randi() % map.edges.size()]
			var ep: PackedVector3Array = e["pts"]
			var p := ep[rng.randi() % ep.size()]
			c = Vector2(p.x + rng.randf_range(-12.0, 12.0), p.z + rng.randf_range(-12.0, 12.0))
		var yaw := rng.randf_range(-PI, PI)
		var got := not world.query(c, yaw, spec.width_m * 0.5, spec.length_m * 0.5, y).is_empty()
		var want := brute_hit(c, yaw, spec.width_m * 0.5, spec.length_m * 0.5, y)
		if got != want:
			disagree += 1
		if want:
			hits += 1
		else:
			frees += 1
	check(disagree == 0 and hits >= 40 and frees >= 40, "grid collision agrees with a plain overlap test on 900 random truck poses (%d hits, %d free, %d disagreements)" % [hits, frees, disagree])
	var probe := Collision.new()
	probe.add_obb("a", 0.0, 0.0, 5.0, 1.0, 0.0)
	var hit1 := not probe.query(Vector2(0, 0), 0.0, 1.2, 4.0).is_empty()
	probe.remove_box("a")
	check(hit1 and probe.query(Vector2(0, 0), 0.0, 1.2, 4.0).is_empty() and probe.boxes.is_empty(), "a removed box no longer blocks")

# Plain separating-axis overlap of the truck rectangle with every box, ignoring the grid.
func brute_hit(c: Vector2, yaw: float, hw: float, hl: float, y: float) -> bool:
	var f := Vector2(-sin(yaw), -cos(yaw))
	var r := Vector2(-f.y, f.x)
	for b in world.boxes:
		if not is_nan(y) and (float(b["y1"]) < y - 0.6 or float(b["y0"]) > y + 3.6):
			continue
		var bu: Vector2 = b["ux"]
		var bv: Vector2 = b["uz"]
		var d := Vector2(b["cx"], b["cz"]) - c
		var apart := false
		for a in [f, r, bu, bv]:
			var ra: float = hl * absf(a.dot(f)) + hw * absf(a.dot(r))
			var rb: float = float(b["hx"]) * absf(a.dot(bu)) + float(b["hz"]) * absf(a.dot(bv))
			if ra + rb - absf(d.dot(a)) <= 0.0001:
				apart = true
				break
		if not apart:
			return true
	return false

# ---------------------------------------------------------------- driving, both directions
func test_driving() -> void:
	var nb := run_plan(plan_of(["nb_in", "nb_out"]))
	check(nb["done"] and nb["impacts"].is_empty() and nb["off"] == 0 and nb["max_cross"] < 0.5, "northbound: the truck drives the whole %.0f m in %.0f s game time, %.2f m from the line at worst, no impacts, never off the road" % [nb["len"], nb["t"], nb["max_cross"]])
	var sb := run_plan(plan_of(["sb_in", "sb_out"]))
	check(sb["done"] and sb["impacts"].is_empty() and sb["off"] == 0 and sb["max_cross"] < 0.5, "southbound: the truck drives the whole %.0f m in %.0f s game time, %.2f m from the line at worst, no impacts, never off the road" % [sb["len"], sb["t"], sb["max_cross"]])
	check(absf(float(nb["t"]) - float(sb["t"])) < 15.0 and absf(float(nb["len"]) - float(sb["len"])) < 20.0, "both directions take about the same time (%.0f s and %.0f s)" % [nb["t"], sb["t"]])
	check(float(nb["max_dy"]) < 0.2 and float(sb["max_dy"]) < 0.2, "crossing the bridges the truck stays on the deck and never drops to the road below (largest height step %.3f m)" % maxf(nb["max_dy"], sb["max_dy"]))
	var slice := slice_plan(plan_of(["nb_in", "nb_out"]), 200.0, 1500.0)
	var empty := run_plan(slice)
	var loaded := run_plan(slice, 9000)
	check(empty["done"] and loaded["done"] and loaded["impacts"].is_empty() and float(loaded["t"]) > float(empty["t"]), "a loaded truck needs longer over the same 1.3 km (%.1f s against %.1f s empty)" % [loaded["t"], empty["t"]])
	var tn := run_plan(plan_of(["nb_out", "sb_in"]))
	var ts := run_plan(plan_of(["sb_out", "nb_in"]))
	check(tn["done"] and ts["done"] and tn["impacts"].is_empty() and ts["impacts"].is_empty() and tn["off"] == 0 and ts["off"] == 0 and tn["max_cross"] < 1.0 and ts["max_cross"] < 1.0,
		"both turn-around loops can be driven without touching anything (%.2f m and %.2f m from the line)" % [tn["max_cross"], ts["max_cross"]])
	# The slip road, the service road and the dhaba, from 700 m before the slip road to the far side of the dhaba.
	var full := plan_of(["nb_in", "F1_in", "F1_a0", "F1_a1", "F1_out"])
	var to_exit: float = map.route("nb_in", "F1_in")["length"]
	var junction := run_plan(slice_plan(full, to_exit - 700.0, 1.0e9), 0, 300.0)
	check(junction["done"] and junction["impacts"].is_empty() and junction["off"] == 0 and junction["max_cross"] < 1.0,
		"the slip road, the service road and the dhaba are driven through without touching anything (%.0f m, %.2f m from the line)" % [junction["len"], junction["max_cross"]])
	var missed := map.route_after(ei("nb_02"), true, "F1_in")
	var back := run_plan(map.drive_plan(missed["steps"]), 0, 900.0)
	check(back["done"] and back["impacts"].is_empty() and back["off"] == 0, "after a missed slip road the legal route back to the dhaba can be driven (%.0f m)" % back["len"])
	# The road under the bridge is driven without meeting the parapets above it.
	if not crossing.is_empty():
		var uplan := map.drive_plan([{"e": int(crossing["edge"]), "fwd": true}])
		var s := float(crossing["s"])
		var under := run_plan(slice_plan(uplan, maxf(s - 70.0, 0.0), s + 70.0), 0, 120.0)
		check(under["done"] and under["impacts"].is_empty() and under["off"] == 0 and float(under["y_max"]) < float(crossing["deck_y"]) - 3.0,
			"driving the road under the bridge does not touch the parapets above it (height %.1f to %.1f m, deck %.1f m)" % [under["y_min"], under["y_max"], crossing["deck_y"]])

# Things the truck must not be able to drive through.
func test_hazards() -> void:
	var plan := plan_of(["nb_in", "nb_out"])
	var base := RoadMap.plan_point(plan, 500.0)
	# Aim the truck at the median barrier (a right turn when heading north) and keep the power on.
	var v := new_truck()
	RoadGround.place(map, v, base["p"], base["t"])
	v.yaw -= 0.5
	v.speed = 10.0
	v.match_gear()
	var impacts := 0
	var steps := 0
	while steps < 900 and impacts == 0:
		v.step(DT, 0.4, 0.0, 0.0)
		RoadGround.apply(map, v, false, 25.0)
		for e in v.drain_events():
			if e["kind"] == "impact":
				impacts += 1
		steps += 1
	var sb_side := false
	for k in 240:
		v.step(DT, 0.6, 0.0, 0.0)
		var g := RoadGround.apply(map, v, false, 25.0)
		if bool(g["road"]) and String(map.edges[int(g["edge"])]["id"]).begins_with("sb_"):
			sb_side = true
	check(impacts >= 1, "driving at an angle into the median barrier is stopped (impact after %.1f s)" % (steps * DT))
	check(not sb_side, "pushing on with full power, the truck never reaches the opposite carriageway")
	# A road that ends in the pilot map is closed by a barrier the truck cannot pass.
	var e1 := ei("w159767863_3")
	var elen := float(map.edges[e1]["len"])
	var hit := run_plan(slice_plan(map.drive_plan([{"e": e1, "fwd": true}]), elen - 60.0, 1.0e9), 0, 60.0, false)
	var closure_hit := false
	for id in hit["impacts"]:
		closure_hit = closure_hit or String(id).begins_with("closure|")
	var closure: Dictionary = {}
	for c in map.closures:
		if c["edge"] == "w159767863_3":
			closure = c
	var v2: Vehicle = hit["v"]
	var cp: Array = closure["pos"]
	var dir := Vector2(float(closure["dir"][0]), float(closure["dir"][1]))
	check(closure_hit and (Vector2(float(cp[0]), float(cp[2])) - v2.pos).dot(dir) > 0.0, "a road that ends in the pilot map is closed by a barrier the truck stops at, short of it")
	# A bridge parapet keeps the truck on the deck.
	var nb1 := ei("nb_01")
	var br: Array = map.edges[nb1]["bridges"][0]
	var dplan := map.drive_plan([{"e": nb1, "fwd": true}])
	var bp := RoadMap.plan_point(dplan, float(br[0]) + 8.0)
	var v3 := new_truck()
	RoadGround.place(map, v3, bp["p"], bp["t"])
	v3.yaw += 0.35                                   # towards the left parapet
	v3.speed = 8.0
	v3.match_gear()
	var para := 0
	var y_low := INF
	for i in 300:
		v3.step(DT, 0.3, 0.0, 0.0)
		var g := RoadGround.apply(map, v3, false, 25.0)
		y_low = minf(y_low, float(g["y"]))
		for e in v3.drain_events():
			if e["kind"] == "impact":
				para += 1
	check(para >= 1 and y_low > float(bp["p"].y) - 1.0, "a bridge parapet stops the truck and it stays on the deck (lowest %.2f m, deck %.2f m)" % [y_low, bp["p"].y])

# ---------------------------------------------------------------- streaming
func node_count() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))

func box_total(st: RoadStream) -> int:
	var total := 0
	for k in st.cell_boxes:
		total += (st.cell_boxes[k] as Array).size()
	return total

func test_streaming() -> void:
	var w := Collision.new()
	var st := RoadStream.new()
	root.add_child(st)
	st.setup(map, w)
	await process_frame
	var n0 := node_count()
	var plan := plan_of(["nb_in", "nb_out"])
	var a: Vector3 = RoadMap.plan_point(plan, 400.0)["p"]
	var b: Vector3 = RoadMap.plan_point(plan, 3000.0)["p"]
	var centre := Vector2(a.x, a.z)
	st.load_now(centre, 2)
	check(st.loaded.size() == 25 and st.ready_within(centre, 2), "a 2-cell ring loads 25 cells (about 1.25 km square), not the whole map")
	check(w.boxes.size() == box_total(st) and w.boxes.size() > 0, "the collision world holds exactly the boxes of the loaded cells (%d)" % w.boxes.size())
	st.unload_all()
	await process_frame
	await process_frame
	check(st.loaded.is_empty() and w.boxes.is_empty() and node_count() <= n0 + 2, "unloading frees every cell, box and node (%d nodes before, %d after)" % [n0, node_count()])
	# Move 2.6 km along the road, one frame at a time, with worker threads.
	st.threaded = true
	var from := Vector2(a.x, a.z)
	var to := Vector2(b.x, b.z)
	st.load_now(from, 2)
	var peak := 0
	for i in 400:
		st.update(from.lerp(to, float(i) / 399.0))
		peak = maxi(peak, st.loaded.size())
		await process_frame
	var t0 := Time.get_ticks_msec()
	while not st.ready_within(to, 2) and Time.get_ticks_msec() - t0 < 10000:
		st.update(to)
		peak = maxi(peak, st.loaded.size())
		await process_frame
	check(st.ready_within(to, 2), "after a 2.6 km move the cells around the truck are loaded (%d ms to catch up)" % (Time.get_ticks_msec() - t0))
	check(peak <= 49 and st.loaded.size() <= 49, "never more than 49 cells in memory at once (peak %d)" % peak)
	var here := map.cell_of(to.x, to.y)
	var far := 0
	for k in st.loaded:
		if st.cheb(k, here) > 3:
			far += 1
	check(far == 0, "cells more than three cells behind the truck are released")
	check(w.boxes.size() == box_total(st), "no collision boxes leak while streaming (%d boxes for %d cells)" % [w.boxes.size(), st.loaded.size()])
	check(float(st.stats["built"]) > 25 and float(st.stats["freed"]) > 0, "cells were built and freed on the way (%d built, %d freed)" % [st.stats["built"], st.stats["freed"]])
	# Worker-built and directly built cells hold the same boxes.
	var same := true
	for k in st.cells_around(to, 2):
		var direct := RoadMesh.build_cell(map, k.x, k.y)
		var made: Array = st.cell_boxes.get(k, [])
		var want: Array = []
		for o in direct["obbs"]:
			want.append(o["id"])
		made.sort()
		want.sort()
		same = same and made == want
	check(same, "the boxes of streamed cells are exactly the ones a direct build produces")
	# Cycling: memory returns to the same level each time.
	var counts: Array = []
	for round in 3:
		st.unload_all()
		await process_frame
		await process_frame
		st.load_now(from, 2)
		await process_frame
		counts.append(node_count())
	check(counts[0] == counts[1] and counts[1] == counts[2], "loading and unloading the same ring three times keeps the node count steady %s" % str(counts))
	st.unload_all()
	st.queue_free()
	await process_frame

# ---------------------------------------------------------------- the road scene (no renderer needed)
func key(r, code: int) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = code
	r._unhandled_key_input(e)

func test_scene() -> void:
	Controls.install()
	var r = load("res://road.tscn").instantiate()
	r.map_dir = "res://map/nh48_sira/"          # the 3.65 km pilot: these checks and views know its places
	root.add_child(r)
	r.set_physics_process(false)
	r.set_process(false)
	await process_frame
	check(r.map.ok and r.veh != null and r.stream.loaded.size() >= 9, "the road scene starts, loads the map and the nine cells around the truck")
	var start: Vector2 = r.veh.pos
	# Phase 3: the game now opens at Depot A, on its quiet access road, facing north (it used to open on the carriageway).
	check(r.veh.forward_vec(r.veh.yaw).y < -0.9, "it starts facing north on Depot A's road")
	check(bool(r.ground["road"]) and String(r.road_label.text) != "" and String(r.status.text).begins_with("Heading N"), "the HUD names the road and the heading (%s / %s)" % [r.road_label.text, r.status.text])
	key(r, KEY_1)
	r.refresh(0.0)
	check(String(r.road_label.text) == "NH 48 toward Chitradurga", "key 1 still puts the truck on the northbound carriageway (%s)" % r.road_label.text)
	start = r.veh.pos
	check(String(r.credit_label.text).contains("OpenStreetMap contributors"), "the OpenStreetMap credit is always on screen")
	check(not r.credits_panel.visible, "the credits panel starts closed")
	key(r, KEY_F1)
	check(r.credits_panel.visible, "F1 opens the credits")
	key(r, KEY_F1)
	check(not r.credits_panel.visible, "F1 closes them again")
	key(r, KEY_2)
	await process_frame
	check(r.veh.forward_vec(r.veh.yaw).y > 0.9 and r.veh.pos.distance_to(start) > 50.0, "key 2 puts the truck on the southbound carriageway facing south")
	check(r.stream.loaded.size() >= 9 and r.stream.ready_within(r.veh.pos, 1), "the cells follow the truck after a jump")
	key(r, KEY_3)
	await process_frame
	check(bool(r.ground["road"]) and String(r.map.edges[int(r.ground["edge"])]["id"]).begins_with("nb_"), "key 3 puts the truck on the northbound carriageway before the dhaba exit")
	var cam0: int = r.view
	key(r, KEY_C)
	check(r.view == (cam0 + 1) % 3, "C changes the camera")
	key(r, KEY_C)
	key(r, KEY_C)
	key(r, KEY_T)
	check(r.veh.cargo_kg == r.CARGO_KG and r.art.freight.visible, "T loads the truck")
	key(r, KEY_T)
	check(r.veh.cargo_kg == 0 and not r.art.freight.visible, "T unloads it")
	key(r, KEY_F4)
	check(r.wet, "F4 wets the road")
	key(r, KEY_F4)
	check(not r.wet, "F4 dries it again")
	key(r, KEY_SPACE)
	check(r.veh.parked, "Space sets the parking brake")
	key(r, KEY_SPACE)
	check(not r.veh.parked, "Space releases it")
	key(r, KEY_1)
	r.traffic.set_density("off")                # this check is about the road and the autopilot; traffic has its own tests
	# Autopilot through the scene's own physics step, 20 s of game time.
	key(r, KEY_X)
	check(r.ap_on, "X starts the autopilot")
	var before: Vector2 = r.veh.pos
	for i in 1200:
		r._physics_process(DT)
		if i % 20 == 0:
			r._process(DT * 20.0)
	for i in 400:
		if r.stream.ready_within(r.veh.pos, 1):
			break
		r._process(DT)
		await process_frame
	var moved: float = r.veh.pos.distance_to(before)
	check(moved > 150.0 and r.veh.speed > 10.0, "the autopilot drove the truck %.0f m in 20 s" % moved)
	check(bool(r.ground["road"]) and r.stream.ready_within(r.veh.pos, 1), "the road cells kept up with the truck")
	key(r, KEY_X)
	check(not r.ap_on, "X switches it off again")
	# The compiled terrain ends at its border and the truck cannot cross it.
	r.veh.pos = Vector2(r.map.t_x0 - 100.0, 0.0)
	r.veh.speed = 10.0
	r._keep_inside_map()
	check(r.veh.pos.x >= r.map.t_x0 + 11.9 and r.veh.speed == 0.0, "the truck cannot leave the compiled area")
	r.stream.unload_all()
	r.queue_free()
	await process_frame
