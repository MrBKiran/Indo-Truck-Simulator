extends SceneTree
# Picture check for the 30 km map (not part of the game): depots, trucks, the town, the office screen and the seasons.
#   Godot --path . --position -3000,50 --script res://tools/phase4_shot.gd -- <output folder> [part of a label ...]
# The save files it uses are scratch ones, never the player's.

const RoadMap = preload("res://core/road_map.gd")
const Money = preload("res://core/money.gd")

var r
var out := "."

func _initialize() -> void:
	call_deferred("run")

func snap(label: String, frames := 10) -> void:
	r.ttl = 0.0
	for i in frames:
		await process_frame
	r.ttl = 0.0
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + label + ".png")
	print("%s: %d draws, %dk triangles" % [label, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0)])

func at_depot(id: String, back: float) -> void:
	var s: Dictionary = r.job.sites[id]
	var ax: Vector2 = s["axis"]
	var c: Vector2 = (s["road_c"] as Vector2) - (s["face"] as Vector2) * 6.3 - ax * back
	r.place_at(Vector3(c.x, r.map.terrain_h(c.x, c.y), c.y), ax, 0.0)
	r.veh.parked = true
	r.stream.load_now(r.veh.pos, 2)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else "."
	var want := func(label: String) -> bool:
		if args.size() < 2:
			return true
		for i in range(1, args.size()):
			if label.contains(args[i]):
				return true
		return false
	r = load("res://road.tscn").instantiate()
	r.save_path = "user://shot_save.json"
	r.auto_path = "user://shot_auto.json"
	root.add_child(r)
	for i in 5:
		await process_frame
	r.job.clock.minutes = 560.0
	r.traffic.set_density("off")
	for id: String in ["A", "B", "C", "D", "E", "F"]:
		if want.call("depot_" + id):
			at_depot(id, 14.0)
			r.view = 0
			await snap("depot_" + id)
		if want.call("depotcam_" + id):
			at_depot(id, 0.0)
			r.set_process(false)
			var s: Dictionary = r.job.sites[id]
			var eye: Vector2 = s["road_c"] - (s["axis"] as Vector2) * 26.0 + (s["face"] as Vector2) * 9.0
			var to: Vector2 = s["building_c"]
			r.cam.global_position = Vector3(eye.x, r.map.terrain_h(eye.x, eye.y) + 7.0, eye.y)
			r.cam.look_at(Vector3(to.x, float(s["building_y"]) + 2.5, to.y))
			await snap("depotcam_" + id)
			r.set_process(true)
	for id: String in r.job.market.cfg["company_trucks"]:
		if want.call("truck_" + id):
			at_depot("C", 0.0)
			var sp = r.job.market.spec_of(id)
			r.veh.set_spec(sp)
			r.change_truck()
			r.view = 0
			await snap("truck_" + id)
			r.set_process(false)
			var c: Vector3 = r.truck.global_position
			var f := Vector3(-sin(r.veh.yaw), 0, -cos(r.veh.yaw))
			var side := Vector3(f.z, 0, -f.x)
			r.cam.global_position = c + f * 9.5 - side * 7.0 + Vector3(0, 3.0, 0)
			r.cam.look_at(c + Vector3(0, 1.5, 0))
			await snap("truck_" + id + "_front")
			r.set_process(true)
	for i in 5:
		if want.call("office_%d" % i):
			at_depot("A", 0.0)
			if i == 1 and r.job.company.trucks.is_empty():
				r.job.ledger.post("test/money", "driver", 9000000, "TEST", "test money", 0)
				r.job.company.buy(r.job.market.spec_of("light_4x2_open"), true, r.job.ledger, 0)
			r.office.open(r.job, r.veh)
			r.office.page = i
			r.office.refresh(true)
			await snap("office_%d" % i)
			r.office.visible = false
	for t: Array in [["town_chase", 0, 900.0], ["town_cab", 1, 2500.0], ["town_cab2", 1, 3600.0]]:
		if want.call(String(t[0])):
			r.traffic.set_density("medium")
			r.view = int(t[1])
			r.place_on(["n1427172224", "n11888270917"], float(t[2]), 6.0)
			r.stream.load_now(r.veh.pos, 2)
			await snap(String(t[0]), 60)
	for m: Array in [["season_winter_mist", 340, 430.0], ["season_feb", 0, 560.0], ["season_summer", 60, 560.0], ["season_monsoon", 160, 560.0], ["season_post", 250, 560.0]]:
		if want.call(String(m[0])):
			r.traffic.set_density("medium")
			r.view = 0
			r.job.clock.minutes = float(m[1]) * 1440.0 + float(m[2])
			r.wx_minutes = -1.0e9
			r.place_on(["nb_in", "nb_out"], 5200.0, 14.0)
			r.stream.load_now(r.veh.pos, 2)
			await snap(String(m[0]), 40)
	quit(0)
