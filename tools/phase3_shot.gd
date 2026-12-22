extends SceneTree
# Visual check helper for Phase 3 (not part of the game). Run WITH a display:
#   Godot_v4.8-stable_win64_console.exe --path <project> --script res://tools/phase3_shot.gd -- <output folder>
# It puts the truck at the depots, the fuel station, a toll gate and on the highway at different times and in rain,
# and saves PNG screenshots. It uses the same functions the keys call.

const RoadMap = preload("res://core/road_map.gd")
const RoadGround = preload("res://core/road_ground.gd")

var r
var out := ""

func shot(label: String, frames := 8) -> void:
	for i in frames:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out + "/" + label + ".png")
	print("saved ", label)

func at_bay(id: String, back_m := 0.0) -> void:
	var s: Dictionary = r.job.sites[id]
	var b: Dictionary = s["bay"]
	var c: Vector2 = b["c"]
	var f: Vector2 = b["f"]
	var q := c - f * back_m
	RoadGround.place(r.map, r.veh, Vector3(q.x, float(s["y"]), q.y), f)
	r.veh.speed = 0.0
	r.apply_ground()
	r.stream.unload_all()
	r.stream.load_now(r.veh.pos, 2)
	r.traffic.clear_zone(r.veh.pos, 60.0)

func route_s(via: Array, q: Vector2) -> float:
	var m: RoadMap = r.map
	var plan := m.drive_plan(m.route_via(via)["steps"])
	var best := INF
	var best_s := 0.0
	var s := 0.0
	while s < 4000.0:
		var pp := RoadMap.plan_point(plan, s)
		var d := Vector2(pp["p"].x, pp["p"].z).distance_to(q)
		if d < best:
			best = d
			best_s = s
		s += 4.0
	return best_s

# The bay rules want the truck parked and still for a moment (dwell_s) before Enter works.
func hold_still() -> void:
	var n := 0
	while r.job.park_timer < 2.2 and n < 600:
		await process_frame
		n += 1

func at_time(minutes: float) -> void:
	r.job.clock.minutes = minutes
	r.wx_minutes = -1.0e9

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else "."
	r = load("res://road.tscn").instantiate()
	r.map_dir = "res://map/nh48_sira/"          # the 3.65 km pilot: these checks and views know its places
	root.add_child(r)
	for i in 30:
		await process_frame
	r.traffic.set_density("off")
	at_time(8.0 * 60.0)
	r.stream.load_now(r.veh.pos, 2)
	r.view = 0
	await shot("01_start_chase")
	r.view = 1
	await shot("02_start_cab")
	r.view = 0
	at_bay("A", 0.0)
	r.veh.parked = true
	await shot("03_depot_a_chase_parked", 14)
	r.view = 1
	await shot("04_depot_a_cab_parked")
	await hold_still()
	r.act("interact")
	print("load result: ", r.job.last_result, " cargo_kg ", r.veh.cargo_kg)
	r.view = 0
	await shot("05_depot_a_loaded", 10)
	at_bay("A", 55.0)
	r.veh.parked = false
	await shot("06_depot_a_approach")
	at_bay("FUEL", 0.0)
	r.veh.parked = true
	await shot("07_fuel_station", 14)
	r.view = 1
	await shot("08_fuel_station_cab")
	r.view = 0
	r.veh.parked = false
	var g1: Dictionary = r.job.gates[0]
	var s1 := route_s(["nb_in", "nb_out"], g1["origin"])
	r.place_on(["nb_in", "nb_out"], s1 - 45.0, 14.0)
	r.stream.load_now(r.veh.pos, 2)
	await shot("09_toll_gantry_chase", 10)
	r.view = 1
	await shot("10_toll_gantry_cab")
	r.view = 0
	r.traffic.set_density("high")
	r.place_on(["nb_in", "nb_out"], 650.0, 18.0)
	r.stream.load_now(r.veh.pos, 2)
	for i in 240:
		await process_frame
	await shot("11_traffic_chase", 4)
	r.view = 1
	await shot("12_traffic_cab", 4)
	r.view = 0
	print("traffic alive ", r.traffic.count_alive(), " drawn ", r.tview.drawn, " pool ", r.tview.pool.size())
	r.traffic.set_density("medium")
	at_time(18.0 * 60.0 + 20.0)
	await shot("13_dusk_chase", 10)
	at_time(20.5 * 60.0)
	await shot("14_night_chase", 10)
	r.view = 1
	await shot("15_night_cab", 4)
	r.view = 0
	at_bay("A", 20.0)
	await shot("16_night_depot_a", 10)
	at_time(13.0 * 60.0)
	r.act("wet")
	r.place_on(["nb_in", "nb_out"], 650.0, 16.0)
	r.stream.load_now(r.veh.pos, 2)
	for i in 400:
		await process_frame
	await shot("17_rain_chase", 4)
	r.view = 1
	await shot("18_rain_cab", 4)
	print("wx ", r.wx)
	r.view = 2
	await shot("19_overhead", 4)
	quit(0)
