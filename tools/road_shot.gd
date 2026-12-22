extends SceneTree
# Visual check helper for the Phase 2 road (not part of the game). Run WITH a display:
#   Godot_v4.8-stable_win64_console.exe --path <project> --script res://tools/road_shot.gd -- <output folder>
# It places the truck at fixed points of the NH 48 pilot and saves PNG screenshots. It uses the same functions
# the number keys and the camera key call.

const RoadMap = preload("res://core/road_map.gd")
const RoadGround = preload("res://core/road_ground.gd")

var r
var out := ""

func shot(label: String) -> void:
	for i in 6:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out + "/" + label + ".png")
	print("saved ", label, " ", img.get_size())

# Truck at a route point, optionally already moving.
func at_route(via: Array, s: float, v := 0.0) -> void:
	r.place_on(via, s, v)
	r.stream.load_now(r.veh.pos, 2)

func at_edge_point(edge_id: String, frac: float, reverse := false) -> void:
	var m: RoadMap = r.map
	var ei: int = m.edge_by_id[edge_id]
	var steps := [{"e": ei, "fwd": not reverse}]
	var plan := m.drive_plan(steps)
	var pp := RoadMap.plan_point(plan, m.edges[ei]["len"] * frac)
	RoadGround.place(m, r.veh, pp["p"], pp["t"])
	r.ground = RoadGround.apply(m, r.veh, false, r.TOP_MPS)
	r.stream.unload_all()
	r.stream.load_now(r.veh.pos, 2)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else "."
	r = load("res://road.tscn").instantiate()
	r.map_dir = "res://map/nh48_sira/"          # the 3.65 km pilot: these checks and views know its places
	root.add_child(r)
	for i in 20:
		await process_frame
	r.stream.load_now(r.veh.pos, 2)
	await shot("01_chase_northbound_start")
	r.view = 1
	await shot("02_cab_northbound_start")
	r.view = 0
	at_route(["nb_in", "F1_in"], 1480.0)
	r.view = 1
	await shot("03_cab_before_dhaba_exit")
	var m: RoadMap = r.map
	var to_exit: float = m.route("nb_in", "F1_in")["length"]
	at_route(["nb_in", "F1_in", "F1_a0", "F1_a1", "F1_out"], to_exit - 40.0)
	r.view = 0
	await shot("04_chase_service_road_before_dhaba")
	at_route(["nb_in", "F1_in", "F1_a0", "F1_a1", "F1_out"], to_exit + 4.0)
	await shot("05_chase_dhaba_entry")
	r.view = 1
	await shot("06_cab_dhaba_entry")
	r.view = 2
	r.act("perf")
	await shot("07_overhead_dhaba_perf")
	r.act("perf")
	r.view = 0
	at_route(["nb_in", "nb_out"], 1285.0)
	await shot("08_chase_on_bridge")
	# The road that passes under the northbound bridge.
	var ei: int = m.edge_by_id["nb_01"]
	var bridge: Array = m.edges[ei]["bridges"][0]
	var plan := m.drive_plan([{"e": ei, "fwd": true}])
	var bp := RoadMap.plan_point(plan, (float(bridge[0]) + float(bridge[1])) * 0.5)
	var best := INF
	var best_edge := -1
	var best_i := 0
	for k in m.edges.size():
		var e: Dictionary = m.edges[k]
		if e["kind"] == "carriageway":
			continue
		var pts: PackedVector3Array = e["pts"]
		for i in pts.size():
			var d := Vector2(pts[i].x - bp["p"].x, pts[i].z - bp["p"].z).length()
			if d < best and pts[i].y < bp["p"].y - 3.0:
				best = d
				best_edge = k
				best_i = i
	print("road under the bridge: edge ", m.edges[best_edge]["id"] if best_edge >= 0 else "none", " at ", snappedf(best, 0.1), " m")
	if best_edge >= 0:
		var e: Dictionary = m.edges[best_edge]
		var s0: float = (e["cum"] as PackedFloat32Array)[best_i]
		var pl := m.drive_plan([{"e": best_edge, "fwd": true}])
		var back := RoadMap.plan_point(pl, maxf(s0 - 45.0, 1.0))
		RoadGround.place(m, r.veh, back["p"], back["t"])
		r.ground = RoadGround.apply(m, r.veh, false, r.TOP_MPS)
		r.stream.unload_all()
		r.stream.load_now(r.veh.pos, 2)
		await shot("09_chase_road_under_bridge")
		print("truck y ", snappedf(r.ground["y"], 0.1), " deck y ", snappedf(bp["p"].y, 0.1))
	at_route(["nb_out", "sb_in"], 20.0)
	await shot("10_chase_turnaround_loop")
	at_edge_point("w159767863_3", 0.78)
	await shot("11_chase_road_closed_sign")
	at_route(["sb_in", "sb_out"], 400.0)
	r.view = 1
	await shot("12_cab_southbound")
	Input.action_press("rear_view")
	await shot("13_rear_view")
	Input.action_release("rear_view")
	r.view = 0
	at_route(["nb_in", "nb_out"], 600.0, 18.0)
	r.act("road_load")
	await shot("14_chase_loaded_truck")
	quit(0)
