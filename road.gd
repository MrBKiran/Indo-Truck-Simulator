extends Node3D
# The NH 48 pilot road near Sira (Phase 2): streamed road cells, the truck on the compiled ground, cameras, HUD,
# an optional autopilot and the same 35 s benchmark protocol as the yard (5 s warm-up + 30 s measured).
# Rules live in core/*. This file reads input, draws, and wires the pieces together.
#
# Map data (c) OpenStreetMap contributors, ODbL. Elevation: SRTM through the Mapzen/AWS terrain tiles. See credits.txt.

const RoadMap = preload("res://core/road_map.gd")
const RoadStream = preload("res://core/road_stream.gd")
const RoadGround = preload("res://core/road_ground.gd")
const Autodrive = preload("res://core/autodrive.gd")
const Vehicle = preload("res://core/vehicle.gd")
const Spec = preload("res://core/vehicle_spec.gd")
const Collision = preload("res://core/collision.gd")
const Art = preload("res://art.gd")
const CabHud = preload("res://cab_hud.gd")
const CabInterior = preload("res://core/cab_interior.gd")
const Mirrors = preload("res://core/mirrors.gd")
const Horizon = preload("res://core/horizon.gd")
const Look = preload("res://core/look.gd")
const Controls = preload("res://core/controls.gd")
const RoadRun = preload("res://core/road_run.gd")
const RoadSites = preload("res://core/road_sites.gd")
const SkyRig = preload("res://core/sky_rig.gd")
const Traffic = preload("res://core/traffic.gd")
const TrafficView = preload("res://core/traffic_view.gd")
const Weather = preload("res://core/weather.gd")
const Gps = preload("res://core/gps.gd")
const GpsCard = preload("res://core/gps_card.gd")
const SaveStore = preload("res://core/save_store.gd")
const Money = preload("res://core/money.gd")
const DayNight = preload("res://core/day_night.gd")
const Season = preload("res://core/season.gd")
const TruckModel = preload("res://core/truck_model.gd")
const OfficePanel = preload("res://core/office_panel.gd")
const MapPanel = preload("res://core/map_panel.gd")

var save_path := "user://road_save.json"     # K / L (variables so a test can point them at scratch files)
var auto_path := "user://road_auto.json"     # the autosave, F9
const DENSITIES := ["off", "low", "medium", "high"]
const BENCH_MINUTES := 630.0           # the 35 s test always runs at 10:30 on a dry day, so its numbers can be compared
const BENCH_SCENES := {
	"day": {"minutes": 630.0, "rain": 0.0},
	"night": {"minutes": 1290.0, "rain": 0.0},
	"rain": {"minutes": 840.0, "rain": 0.9},
}
const TOP_MPS := 25.0                 # game value for the truck's top speed (90 km/h), not a legal or manufacturer figure
const WARM := 5.0
const SAMPLE := 30.0
const RING := 120
const STREAM_RING := 2
const CARGO_KG := 8000

# name -> route waypoints (graph node ids), metres along the route to start at, start speed (m/s), caption
const SPAWNS := {
	"spawn_1": {"via": ["nb_in", "nb_out"], "s": 60.0, "v": 0.0, "text": "Northbound start, towards Chitradurga"},
	"spawn_2": {"via": ["sb_in", "sb_out"], "s": 60.0, "v": 0.0, "text": "Southbound start, towards Tumakuru"},
	"spawn_3": {"via": ["nb_in", "F1_in"], "s": 1500.0, "v": 0.0, "text": "Northbound, 370 m before the dhaba exit"},
}
const BENCH_ROUTES := {
	"junction": {"via": ["nb_in", "F1_in", "F1_a0", "F1_a1", "F1_out", "nb_out"], "s": 1450.0, "v": 16.0},
	"highway": {"via": ["nb_in", "nb_out"], "s": 100.0, "v": 0.0},
}
const KIND_TEXT := {"carriageway": "carriageway", "road": "road", "service": "service road", "link": "slip road",
	"access": "dhaba road", "turnaround": "turn-around loop"}

var map := RoadMap.new()
var map_dir := RoadMap.LONG_DIR      # the 30 km map; tests and tools set RoadMap.DIR for the 3.65 km pilot before adding the scene
var map_id := ""
var map_panel: MapPanel            # M: the map screen, the world stands still while it is open
var waypoint := {}                  # a GPS goal chosen on the map screen, {} = follow the order
var office: OfficePanel               # U at a depot: orders, trucks, company, accounts
var world := Collision.new()
var stream: RoadStream
var art := Art.new()
var truck: Node3D
var veh: Vehicle
var ap := Autodrive.new()
var ap_on := false
var cam: Camera3D
var sun: DirectionalLight3D
var overlay: Control
var dashboard: Control
var cab3d := {}                     # the 3D cab interior (core/cab_interior.gd), a child of the camera
var horizon := {}                   # distant hills and clouds that follow the camera (core/horizon.gd)
var rear_frame: Control
var cab_dash: Control
var mirrors = Mirrors.new()
var wipe := 0.0                     # where the wipers are in their swing
var controls: Label
var info: Label
var title_label: Label
var road_label: Label
var status: Label
var loadline: Label
var guide: Label
var meter: Label
var task: Label
var fps_label: Label
var banner: Label
var prompt_label: Label             # "ENTER  Load ..." while the truck stands in a bay
var credit_label: Label
var credits_panel: Control
var credits_text: Label
var perf_label: Label
var perf_panel: Control
var bottom_nodes: Array[Control] = []
var hud: Control                    # the info panels as a group; hidden until H (or while the 35 s test runs)
var hud_on := false                 # what H toggles
var hud_hint: Label                 # the small reminder in the bottom left corner
var load_error := ""
var note := ""
var ttl := 0.0
var low := false
var view := 1                       # 0 chase (top) view, 1 driver's cab, 2 overhead: the road opens in the driver's seat
var bench_view := 0                 # the view used while the 35 s test runs: 0 chase (the default), 1 cab (road_bench.gd -- cab)
var rear := false
var wet := false
var perf_on := false
var running := false
var bench_name := "junction"
var start_us := 0
var prev_us := 0
var frames: Array[float] = []
var report := ""
var bench_time := 0.0
var bench_draw := PackedFloat32Array()
var bench_prim := PackedFloat32Array()
var ring := PackedFloat32Array()
var ring_i := 0
var ring_n := 0
var stats_t := 0.0
var last_ms := 0.0
var phys_ms := 0.0
var bench_from := Vector2.ZERO         # where the measured drive began, and the damage before it: a run that crashed is no result
var bench_damage := 0.0
var phys_ms_max := 0.0
var phys_ms_sum := 0.0
var phys_n := 0
var ground := {}
var vis_pitch := 0.0
var closed_note_cell := Vector2i(1 << 30, 1 << 30)
var env: Environment
var sky_mat: ShaderMaterial
var rig := SkyRig.new()
var job: RoadRun                    # the delivery: orders, tolls, fuel, meals, the business clock and the books
var sites: RoadSites                # depots, fuel station and toll gantries, streamed with the cells
var weather: Weather
var wx := {"rain": 0.0, "cloud": 0.0, "wetness": 0.0, "temp_c": 28.0, "state": "Clear", "visibility_m": 520.0, "month": 1}
var wx_minutes := -1.0e9
var traffic: Traffic
var tview: TrafficView
var gps := Gps.new()
var gps_info := {"ok": false, "text": "", "dist_m": 0.0, "to_turn_m": 0.0, "turn": "none", "arrow": 0}
var gps_t := 0.0
var gps_card: GpsCard
var sky := {}                       # the last time-of-day record (core/day_night.gd)
var bench_traffic := "off"          # the 35 s test runs without traffic unless road_bench.gd asks for it
var bench_scene := "day"
var autosave_pending := false       # an autosave is due: written when the truck is slow, or after 5 s at the latest
var autosave_wait := 0.0
var density_before := ""            # the player's traffic setting, restored after the 35 s test
var job_error := ""

func _ready() -> void:
	Controls.install()
	ring.resize(RING)
	var loaded := map.load_map(map_dir)
	map_id = String(map.manifest.get("map_id", ""))
	_environment()
	if not loaded:
		load_error = map.error
		cam = Camera3D.new()
		add_child(cam)
		cam.current = true
		make_hud()
		banner.text = "Road data could not be loaded: %s" % load_error
		ttl = 1.0e9
		return
	veh = Vehicle.new(Spec.load_default("rigid_4x2_unbranded"))
	veh.world = world
	art.root = self
	truck = art.make_truck(veh.spec.model)
	art.freight.visible = false
	job = RoadRun.new()
	if not job.setup(map, veh.spec):
		job_error = "; ".join(job.errors)
		push_warning("road job: " + job_error)
	if job.market != null:                               # every truck is built now, so changing one never stops the game
		TruckModel.warm(job.market.cfg["company_trucks"].map(func(id: Variant) -> Dictionary: return job.market.spec_of(String(id)).model))
	sites = RoadSites.new()
	if job_error == "":
		sites.setup(job, map)
	stream = RoadStream.new()
	add_child(stream)
	stream.setup(map, world)
	stream.sites = sites if job_error == "" else null
	weather = Weather.new(7, int(job.cfg.get("start_day_of_year", 43)))
	if job.market != null:
		Look.month = job.month()
		weather.mist_k = Season.mist(Look.region_id)
	traffic = Traffic.new()
	if not traffic.setup(map, 20260221, "", job.cfg.get("traffic", {})):
		push_warning("traffic: " + traffic.error)
	traffic.attach_world(world)
	tview = TrafficView.new()
	add_child(tview)
	tview.setup(traffic)
	cam = Camera3D.new()
	add_child(cam)
	cam.far = 560.0
	cam.near = 0.10
	cam.current = true
	cab3d = CabInterior.build(cam)
	mirrors.setup(self, truck, cab3d["mirrors"])
	make_hud()
	start_job()
	refresh(0.0)

func _environment() -> void:
	var light := SkyRig.make_scene_light(self)
	sun = light[0]
	env = light[1]
	sky_mat = light[2]
	Look.month = 0
	Look.set_region(Look.region_for_map(map_id))
	Look.apply_quality(Look.quality, sun, get_viewport())
	horizon = Horizon.build(self, Look.region())
	rig.setup(self, sun, env, sky_mat, horizon)

# ---------------------------------------------------------------- the delivery
# Puts the truck at the start of the job: on Depot A's road, facing its bay, with a full tank and an empty body.
func start_job() -> void:
	waypoint = {}
	var st: Dictionary = job.cfg.get("start", {})
	if job_error == "" and st.has("depot"):
		var at := job.start_pose()
		place_at(at["p"], at["t"], 0.0)
		veh.parked = false
		traffic.clear_zone(veh.pos, 60.0)
		show_note("%s is ahead on the left    /    park in the marked bay and press Enter" % job.dname(String(st["depot"])))
		return
	if job_error != "" or st.is_empty() or not place_on(st["via"], float(st["s"]), 0.0):
		spawn("spawn_1")
		return
	veh.parked = false
	traffic.clear_zone(veh.pos, 60.0)
	show_note("Depot A is ahead    /    park in the marked bay and press Enter to load")

# What a slower vehicle in the truck's lane allows the autopilot to do: it never plans to close on one.
func lead_cap() -> float:
	if traffic == null or traffic.vehicles.is_empty():
		return INF
	var f := veh.forward_vec(veh.yaw)
	var r := Vector2(-f.y, f.x)
	var cap := INF
	for v: Dictionary in traffic.near(veh.pos, 110.0):
		var p: Vector3 = traffic.pose(v)["p"]
		var rel := Vector2(p.x, p.z) - veh.pos
		var ahead := rel.dot(f)
		if ahead <= 0.0 or absf(rel.dot(r)) > 2.6 + float(v["wid"]) * 0.5:
			continue
		var gap := ahead - float(v["len"]) * 0.5 - veh.spec.length_m * 0.5
		cap = minf(cap, float(v["v"]) + sqrt(maxf(gap - 9.0, 0.0) * 2.0 * 1.3))
	return cap

# ---------------------------------------------------------------- placing the truck
# Puts the truck on a route at `s` metres from its start, facing along it, and loads the cells around it.
func place_on(via: Array, s: float, v: float) -> bool:
	var r := map.route_via(via)
	if not r["ok"]:
		return false
	var plan := map.drive_plan(r["steps"])
	var pp := RoadMap.plan_point(plan, s)
	return place_at(pp["p"], pp["t"], v)

func place_at(p: Vector3, t: Vector2, v: float) -> bool:
	RoadGround.place(map, veh, p, t)
	veh.speed = v
	veh.fuel_l = veh.spec.start_l
	if v > 0.0:
		veh.match_gear()
	else:
		veh.gear = 1
	veh.damage = 0.0
	ap_on = false
	closed_note_cell = Vector2i(1 << 30, 1 << 30)
	apply_ground()
	vis_pitch = float(ground["grade"])
	stream.unload_all()
	stream.load_now(veh.pos, 1)
	if traffic != null:
		traffic.clear_zone(veh.pos, 45.0)
	return true

# The truck's ground record (height, grade, grip). Grip follows the weather: dry, damp or wet road.
func apply_ground() -> void:
	var wet_now := float(wx["wetness"])
	ground = RoadGround.apply(map, veh, wet_now > 0.5, TOP_MPS, wet_now)

func spawn(key: String) -> void:
	var sp: Dictionary = (job.cfg.get("spawns", SPAWNS) as Dictionary)[key]
	if place_on(sp["via"], float(sp["s"]), float(sp["v"])):
		show_note(String(sp["text"]))
	else:
		show_note("Could not place the truck there")

# ---------------------------------------------------------------- HUD
func panel(host: Node, x: int, y: int, w: int, h: int, col: String) -> ColorRect:
	var a := ColorRect.new()
	host.add_child(a)
	a.color = Color(col)
	a.position = Vector2(x, y)
	a.size = Vector2(w, h)
	return a

func caption(host: Node, x: int, y: int, w: int, h: int, s: String, sz: int, col: String, center := false) -> Label:
	var a := Label.new()
	host.add_child(a)
	a.add_theme_font_size_override("font_size", sz)
	a.add_theme_color_override("font_color", Color(col))
	a.text = s
	a.position = Vector2(x, y)
	a.size = Vector2(w, h)
	a.clip_text = true
	a.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if center:
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return a

func make_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	overlay = Control.new()
	canvas.add_child(overlay)
	overlay.size = Vector2(1280, 720)
	dashboard = Control.new()
	overlay.add_child(dashboard)
	dashboard.size = overlay.size
	dashboard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cab_dash = cab3d.get("panel")                     # the gauges are part of the 3D cab
	rear_frame = CabHud.new()
	rear_frame.layer = "rear"
	overlay.add_child(rear_frame)
	rear_frame.visible = false
	# The info panels (title, heading, speed, controls) sit in one group that H shows and hides. They start hidden so
	# the road fills the screen; the 35 s test turns them on while it runs, because its countdown is in them.
	hud = Control.new()
	overlay.add_child(hud)
	hud.size = overlay.size
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.visible = false
	panel(hud, 20, 18, 446, 85, "102c37f2")
	panel(hud, 20, 18, 6, 85, "ffb349")
	title_label = caption(hud, 41, 25, 420, 25, "INDO TRUCK SIMULATOR   /   NH 48, SIRA", 15, "ffbf5c")
	road_label = caption(hud, 41, 48, 420, 43, "", 22, "fff7df")
	panel(hud, 480, 18, 490, 85, "102c37ee")
	status = caption(hud, 494, 20, 466, 26, "", 17, "dce9e5")
	loadline = caption(hud, 494, 44, 466, 24, "", 15, "9fd8c9")
	guide = caption(hud, 494, 68, 466, 28, "", 15, "fffaea")
	panel(hud, 990, 18, 270, 85, "102c37ee")
	fps_label = caption(hud, 1009, 23, 235, 35, "", 19, "71e1cb", true)
	info = caption(hud, 1009, 58, 235, 30, "", 15, "dce9e5", true)
	perf_panel = panel(overlay, 990, 108, 270, 130, "102c37ee")
	perf_label = caption(perf_panel, 10, 4, 254, 122, "", 13, "b9ddd3")
	perf_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	perf_panel.visible = false
	bottom_nodes.append(panel(hud, 22, 582, 1236, 114, "112b36f5"))
	bottom_nodes.append(panel(hud, 22, 582, 1236, 3, "42cfb2"))
	meter = caption(hud, 42, 591, 283, 53, "", 28, "ffbf5c")
	task = caption(hud, 325, 590, 910, 52, "", 20, "fffaea")
	controls = caption(hud, 40, 640, 1200, 47, "", 16, "c5e5e0", true)
	bottom_nodes.append(meter)
	bottom_nodes.append(task)
	bottom_nodes.append(controls)
	hud_hint = caption(overlay, 22, 698, 320, 20, "H   Show the info panels", 12, "e8f2ef")
	hud_hint.add_theme_color_override("font_outline_color", Color("12212d"))
	hud_hint.add_theme_constant_override("outline_size", 4)
	banner = caption(overlay, 175, 121, 930, 49, "", 20, "fff7d1", true)
	banner.add_theme_color_override("font_outline_color", Color("12212d"))
	banner.add_theme_constant_override("outline_size", 7)
	credit_label = caption(overlay, 700, 698, 560, 20, "Map data (c) OpenStreetMap contributors (ODbL)    /    F1 credits", 12, "e8f2ef", true)
	credit_label.add_theme_color_override("font_outline_color", Color("12212d"))
	credit_label.add_theme_constant_override("outline_size", 4)
	prompt_label = caption(overlay, 140, 182, 1000, 40, "", 22, "fff7d1", true)
	prompt_label.add_theme_color_override("font_outline_color", Color("12212d"))
	prompt_label.add_theme_constant_override("outline_size", 8)
	gps_card = GpsCard.new()
	overlay.add_child(gps_card)
	gps_card.position = Vector2(22, 626)
	gps_card.size = Vector2(390, 62)
	gps_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	credits_panel = panel(overlay, 140, 120, 1000, 440, "102c37f8")
	credits_text = caption(credits_panel, 20, 14, 960, 412, map.credits if map.ok else "", 15, "e8f2ef")
	credits_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	credits_text.clip_text = false
	credits_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	credits_panel.visible = false
	office = OfficePanel.new()
	overlay.add_child(office)
	office.position = Vector2(150, 64)
	office.size = Vector2(980, 566)
	office.visible = false
	map_panel = MapPanel.new()
	overlay.add_child(map_panel)
	map_panel.size = Vector2(1280, 720)
	map_panel.visible = false

func show_note(s: String) -> void:
	note = s
	ttl = 3.5

# ---------------------------------------------------------------- input
func _unhandled_key_input(event: InputEvent) -> void:
	handle_event(event)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		return
	handle_event(event)

# Where the GPS leads: the place chosen on the map screen, else the depot of the order.
func gps_goal() -> Dictionary:
	return waypoint if not waypoint.is_empty() else job.goal()

func handle_event(event: InputEvent) -> void:
	if map_panel != null and map_panel.visible:
		map_panel.key(event)
		if map_panel.chose != "" and map_panel.waypoint != waypoint:
			waypoint = map_panel.waypoint
			gps_t = 0.0
		return
	if office != null and office.visible:
		if office.key(event)["acted"]:
			wx_minutes = -1.0e9
			request_autosave()
		return
	var action := Controls.press_action(event)
	if action == "":
		return
	if running:
		if action == "quit":
			stop_bench("Benchmark cancelled")
		return
	act(action)

func act(action: String) -> void:
	if veh == null:
		if action == "quit" and not OS.has_feature("web"):
			get_tree().quit()
		elif action == "scene":
			get_tree().change_scene_to_file("res://yard.tscn")
		return
	match action:
		"park":
			veh.parked = not veh.parked
		"reverse":
			if not veh.toggle_reverse():
				show_note("Stop completely before changing direction")
		"camera":
			view = (view + 1) % 3
		"reset":
			start_job()
		"spawn_1", "spawn_2", "spawn_3":
			spawn(action)
		"autopilot":
			toggle_autopilot()
		"road_load":
			if job.contract.state != "offered" or job.returning_empty:
				show_note("The load on board belongs to the order    /    unload it at the depot")
			else:
				veh.cargo_kg = 0 if veh.cargo_kg > 0 else CARGO_KG                # a practice load; the depot's own loading replaces it
				art.freight.visible = veh.cargo_kg > 0
				show_note("Loaded: %d kg    /    slower to accelerate and to stop" % veh.cargo_kg if veh.cargo_kg > 0 else "Empty truck")
		"wet":
			wet = not wet
			if wet:
				weather.force_shower(job.clock.minutes, 50.0, 0.8)
			else:
				weather.clear_forced()
			wx_minutes = -1.0e9
			show_note("Rain    /    wet road, less grip, longer stops" if wet else "Dry road")
		"interact":
			job.interact(veh)
			art.freight.visible = veh.cargo_kg > 0
			show_note(String(job.last_result["text"]))
		"next_order":
			job.cycle_offer()
			show_note(String(job.last_result["text"]))
		"owner_mode":
			job.toggle_mode(veh)
			show_note(String(job.last_result["text"]))
		"office":
			if job.market == null:
				show_note("The office is part of the 30 km map")
			elif String(job.site_at(veh).get("kind", "")) != "depot" or not veh.parked or absf(veh.speed) > 0.05:
				show_note("The office is at the depots    /    park in a depot bay, then press U")
			else:
				office.open(job, veh)
		"map":
			map_panel.open(map, job, veh, gps_goal(), gps.steps, waypoint)
		"rest":
			job.rest(veh)
			wx_minutes = -1.0e9
			show_note(String(job.last_result["text"]))
		"traffic":
			var i := (DENSITIES.find(traffic.density_name) + 1) % DENSITIES.size()
			traffic.set_density(DENSITIES[i])
			traffic.clear_zone(veh.pos, 60.0)
			show_note("Traffic: %s" % DENSITIES[i])
		"region":
			show_region(Look.next_region())
		"quality":
			Look.apply_quality((Look.quality + 1) % Look.QUALITY.size(), sun, get_viewport())
			stream.field.dirty = true
			show_note("Graphics: %s" % String(Look.q()["name"]))
		"save":
			save_run(save_path, true)
		"load":
			load_run(save_path)
		"load_auto":
			load_run(auto_path)
		"credits":
			credits_panel.visible = not credits_panel.visible
		"hud":
			hud_on = not hud_on
			hud.visible = hud_on or running
			hud_hint.text = "H   Hide the info panels" if hud_on else "H   Show the info panels"
		"bench":
			start_bench("junction")
		"resolution":
			low = not low
			get_window().content_scale_size = Vector2i(960, 540) if low else Vector2i(1280, 720)
			overlay.scale = Vector2.ONE * (0.75 if low else 1.0)
			report = ""
			show_note("Internal resolution changed")
		"perf":
			perf_on = not perf_on
			perf_panel.visible = perf_on
			if perf_on:
				update_perf_panel()
		"scene":
			stream.unload_all()
			get_tree().change_scene_to_file("res://yard.tscn")
		"quit":
			if credits_panel.visible:
				credits_panel.visible = false
			elif report != "":
				report = ""
			elif OS.has_feature("web"):                      # a page cannot close itself; quitting would only freeze the picture
				show_note("Press K to save, then close this browser tab")
			else:
				stream.unload_all()
				get_tree().quit()

# Dresses the land as another region of India: soil, plants, hills and haze. The road stays the Sira pilot.
# The land changes with the month: grass, crops, haze and snow. The cells round the truck are built again.
func _new_month() -> void:
	Look.month = job.month()
	weather.mist_k = Season.mist(Look.region_id)
	if stream == null:
		return
	show_region(Look.region_id)
	show_note("%s    /    %s" % [job.MONTHS[Look.month - 1], Season.name_of(Look.region_id, Look.month)])

func show_region(id: String) -> void:
	stream.unload_all()
	stream.set_region(id)
	Horizon.reshape(horizon, stream.region)
	stream.load_now(veh.pos, 1)
	weather.mist_k = Season.mist(id)
	wx_minutes = -1.0e9
	var home := Look.region_for_map(map_id) == id
	show_note("%s    /    %s soil%s" % [String(stream.region["name"]), String(stream.region["soil_group"]), "" if home else "    /    preview on the Sira road"])

# ---------------------------------------------------------------- saving
# K saves the road run (the truck, the order, the books and the clock) in versioned, checksummed, recoverable files;
# the game also writes an autosave a few seconds after a loading, payment, toll, meal or fuel stop.
func save_run(path: String, announce: bool) -> bool:
	var r := SaveStore.write(path, job.save_dict(veh))
	if announce:
		show_note("Saved" if bool(r["ok"]) else "Could not save: %s" % String(r["error"]))
	return bool(r["ok"])

func load_run(path: String) -> bool:
	var rd := SaveStore.read(path)
	if not bool(rd["ok"]):
		show_note("No saved run to load")
		return false
	if not job.restore(rd["payload"], veh):
		show_note("Could not load that save: %s" % job.restore_error)
		return false
	waypoint = {}
	veh.parked = true
	ap_on = false
	closed_note_cell = Vector2i(1 << 30, 1 << 30)
	wx_minutes = -1.0e9
	apply_ground()
	vis_pitch = float(ground["grade"])
	stream.unload_all()
	stream.load_now(veh.pos, 1)
	traffic.clear_zone(veh.pos, 60.0)
	art.freight.visible = veh.cargo_kg > 0
	for e in job.drain_events():
		_job_event(e)
	if job.migrated:
		job.migrated = false
		wx_minutes = -1.0e9
		show_note("Your run from the short map moved to the 30 km map with its money and receipts")
		return true
	show_note("Loaded the saved run%s" % ("    /    recovered from a backup" if bool(rd["recovered"]) else ""))
	return true

# ---------------------------------------------------------------- autopilot
# Drives to the far end of the pilot by the legal route from wherever the truck is (turning round at a loop).
func toggle_autopilot() -> void:
	if ap_on:
		ap_on = false
		show_note("Autopilot off    /    you are driving")
		return
	if not begin_autopilot():
		show_note("Autopilot needs a road under the truck")

func begin_autopilot(goal := "") -> bool:
	var g := RoadGround.sample(map, veh)
	if not bool(g["road"]):
		return false
	var e := int(g["edge"])
	var pts: PackedVector3Array = map.edges[e]["pts"]
	var seg := clampi(int(g["seg"]), 0, pts.size() - 2)
	var t := Vector2(pts[seg + 1].x - pts[seg].x, pts[seg + 1].z - pts[seg].z)
	var fwd := t.dot(veh.forward_vec(veh.yaw)) >= 0.0
	if goal == "":
		goal = "sb_out" if veh.forward_vec(veh.yaw).y < 0.0 else "nb_out"
	var r := map.route_after(e, fwd, goal)
	if not r["ok"]:
		return false
	ap.start(veh, map.drive_plan(r["steps"]), true)
	ap_on = true
	veh.parked = false
	veh.reverse = false
	show_note("Autopilot to the %s end    /    any pedal or steering input takes over" % ("south" if goal == "sb_out" else "north"))
	return true

# ---------------------------------------------------------------- physics
func _physics_process(dt: float) -> void:
	if veh == null or (map_panel != null and map_panel.visible):
		return
	var t0 := Time.get_ticks_usec()
	var throttle := 0.0
	var brake := 0.0
	var steer := 0.0
	update_weather()
	var prev := veh.pos
	var fuel_before := veh.fuel_l
	if ap_on:
		ap.speed_cap = lead_cap()
		var c := ap.command()
		throttle = c["throttle"]
		brake = c["brake"]
		steer = c["steer"]
		if not running and (Controls.throttle() > 0.2 or Controls.brake() > 0.2 or absf(Controls.steer()) > 0.35):
			ap_on = false
			show_note("You have control")
		elif ap.done:
			ap_on = false
			if not running:
				show_note("Autopilot arrived")
	elif not running:
		throttle = Controls.throttle()
		brake = Controls.brake()
		steer = Controls.steer()
	veh.step(dt, throttle, brake, steer)
	_keep_inside_map()
	apply_ground()
	if not running:
		job.step(dt, veh, prev, fuel_before)                 # the business clock, fuel scaling, tolls and the park timer
	traffic.step(dt, {"pos": veh.pos, "yaw": veh.yaw, "speed": veh.speed, "hw": veh.spec.width_m * 0.5, "hl": veh.spec.length_m * 0.5})
	for e in veh.drain_events():
		if e["kind"] == "impact":
			if String(e["id"]).begins_with("ai_"):
				traffic.player_hit(String(e["id"]))
			show_note("Impact at %d km/h    /    Damage %d%%" % [roundi(float(e["speed"]) * 3.6), roundi(veh.damage * 100.0)])
	for e in job.drain_events():
		_job_event(e)
	if autosave_pending:
		autosave_wait += dt
		if autosave_wait >= 5.0 or (autosave_wait >= 1.0 and absf(veh.speed) < 1.0):          # a stop is the quiet moment; never wait more than 5 s
			save_run(auto_path, false)
			autosave_pending = false
	_closure_warning()
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	phys_ms = ms
	phys_ms_max = maxf(phys_ms_max, ms)
	phys_ms_sum += ms
	phys_n += 1

# The compiled terrain ends at the corridor buffer; the truck cannot leave it.
var _last_land := Vector2.ZERO

func _keep_inside_map() -> void:
	var x1 := map.t_x0 + (map.t_nx - 1) * map.t_step - 12.0
	var z1 := map.t_z0 + (map.t_nz - 1) * map.t_step - 12.0
	var p := veh.pos
	var c := Vector2(clampf(p.x, map.t_x0 + 12.0, x1), clampf(p.y, map.t_z0 + 12.0, z1))
	if not map.has_land(map.cell_of(c.x, c.y)):          # the long map is a band along the highway, not a rectangle
		c = _last_land
	else:
		_last_land = c
	if c != p:
		veh.pos = c
		veh.speed = 0.0
		show_note("End of the map")

# The weather at the business clock, refreshed when the clock has moved a little. The 35 s test uses a fixed scene.
func update_weather() -> void:
	if running:
		var rn := float(BENCH_SCENES[bench_scene]["rain"])
		wx = {"rain": rn, "cloud": 0.8 if rn > 0.0 else 0.0, "wetness": 1.0 if rn > 0.0 else 0.0, "temp_c": 28.0, "state": "Test scene",
			"visibility_m": lerpf(520.0, 230.0, clampf(rn * 1.2, 0.0, 1.0)), "month": 1}
		wx_minutes = -1.0e9
		return
	var m := job.clock.minutes
	if absf(m - wx_minutes) < 0.05:
		return
	wx_minutes = m
	if job_error == "" and job.month() != Look.month and map_dir == RoadMap.LONG_DIR:
		_new_month()
	wx = weather.at(m)

# Reacts to what the delivery reported this step: tolls and other money events ask for an autosave.
func _job_event(e: Dictionary) -> void:
	match String(e["kind"]):
		"toll":
			if String(e["status"]) == "created":
				show_note("Toll plaza %s    /    %s paid by FASTag" % [String(e["plaza"]), Money.to_text(int(e["fee_paise"]))])
				request_autosave()
		"truck":
			change_truck()
		"company_day":
			if not running:
				show_note("Day %d    /    the business made %s" % [int(e["day"]), Money.to_text(int(e["net_paise"]))])
			request_autosave()
		"loaded", "company", "paid", "fuel", "meal", "rest", "late", "home", "empty_return":
			request_autosave()

# Shows the truck the driver now sits in. The meshes were built while loading.
func change_truck() -> void:
	truck.queue_free()
	truck = art.make_truck(veh.spec.model)
	mirrors.set_truck(truck, art.truck_scale)
	apply_ground()
	refresh(0.0)

func request_autosave() -> void:
	if not autosave_pending:
		autosave_pending = true
		autosave_wait = 0.0

func _closure_warning() -> void:
	var k := map.cell_of(veh.pos.x, veh.pos.y)
	if k == closed_note_cell:
		return
	for ci in map.cell_slot(k, "closures"):
		var c: Dictionary = map.closures[ci]
		var p: Array = c["pos"]
		var d := Vector2(float(p[0]), float(p[2])) - veh.pos
		if d.length() < 60.0 and d.dot(veh.forward_vec(veh.yaw)) > 0.6 * d.length():      # close, and in front of the truck
			closed_note_cell = k
			show_note("Road closed ahead    /    this road ends on this map")
			return

# ---------------------------------------------------------------- benchmark (same protocol as the yard)
func start_bench(which := "junction") -> void:
	bench_name = which
	var b: Dictionary = (job.cfg.get("bench", BENCH_ROUTES) as Dictionary)[which]
	if not running and traffic.density_name != bench_traffic:
		density_before = traffic.density_name
		traffic.set_density(bench_traffic)
	if not place_on(b["via"], float(b["s"]), float(b["v"])):
		show_note("Benchmark route unavailable")
		return
	stream.load_now(veh.pos, STREAM_RING)
	phys_ms_max = 0.0
	phys_ms_sum = 0.0
	phys_n = 0
	stream.stats["max_apply_ms"] = 0.0
	stream.stats["max_worker_ms"] = 0.0
	view = 0
	frames.clear()
	bench_draw = PackedFloat32Array()
	bench_prim = PackedFloat32Array()
	report = ""
	ttl = 0.0
	running = true
	prev_us = 0
	start_us = Time.get_ticks_usec()
	bench_time = 0.0
	var r := map.route_via(b["via"])
	var plan := map.drive_plan(r["steps"])
	ap.start(veh, plan, false)
	ap_on = true
	bench_from = veh.pos
	bench_damage = veh.damage

func stop_bench(text: String) -> void:
	running = false
	ap_on = false
	report = ""
	end_bench()
	show_note(text)

# Puts the traffic density back to what the player had before the test.
func end_bench() -> void:
	if density_before != "" and traffic.density_name != density_before:
		traffic.set_density(density_before)
	density_before = ""
	wx_minutes = -1.0e9

func resolution_text() -> String:
	return "960 x 540" if low else "1280 x 720"

func record_frame(now: int) -> void:
	bench_time = float(now - start_us) / 1000000.0
	if bench_time >= WARM:
		if prev_us != 0:
			frames.append(float(now - prev_us) / 1000.0)
			if frames.size() % 15 == 0:
				bench_draw.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				bench_prim.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		prev_us = now
	if bench_time >= WARM + SAMPLE:
		running = false
		ap_on = false
		end_bench()
		if frames.is_empty():
			report = "Insufficient frames. Repeat the test."
			return
		var sum := 0.0
		var slow := 0
		for f in frames:
			sum += f
			if f > 100.0:
				slow += 1
		var sorted := frames.duplicate()
		sorted.sort()
		var idx := ceili(0.95 * sorted.size()) - 1
		report = "%s     /     %.1f fps avg     /     p95 %.1f ms     /     %d over 100 ms" % [resolution_text(), 1000.0 * frames.size() / sum, sorted[idx], slow]
		if DisplayServer.get_name() == "headless":
			report = "Headless check only. Display speed unavailable."
		else:
			var f := FileAccess.open("user://last_road_run.txt", FileAccess.WRITE)
			if f != null:
				f.store_line(report)
				f.close()
		print(report)

# ---------------------------------------------------------------- frame loop
func _process(dt: float) -> void:
	if veh == null:
		return
	if running:
		record_frame(Time.get_ticks_usec())
	var f := veh.forward_vec(veh.yaw)
	stream.update(veh.pos + f * clampf(veh.speed * 2.0, 0.0, 60.0))
	rear = Input.is_action_pressed("rear_view")
	last_ms = dt * 1000.0
	ring[ring_i] = last_ms
	ring_i = (ring_i + 1) % RING
	ring_n = mini(ring_n + 1, RING)
	stats_t -= dt
	if stats_t <= 0.0:
		stats_t = 0.5
		if perf_on:
			update_perf_panel()
	refresh(dt)

func update_perf_panel() -> void:
	var s: Array = []
	for i in ring_n:
		s.append(ring[i])
	if s.is_empty():
		return
	s.sort()
	var sum := 0.0
	for v in s:
		sum += v
	var p95: float = s[ceili(0.95 * s.size()) - 1]
	var st: Dictionary = stream.stats
	perf_label.text = "Last %d frames (ms)\navg %.1f   p95 %.1f   max %.1f\nDraw calls %d    Objects %d\nPrimitives %d    Memory %.0f MB\nCells %d    building %d    built %d\nPhysics %.2f ms (max %.2f)\nCell apply max %.1f ms    worker max %.1f ms" % [
		s.size(), sum / s.size(), p95, s[s.size() - 1],
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		stream.loaded.size(), stream.jobs.size(), st["built"],
		phys_ms, phys_ms_max, st["max_apply_ms"], st["max_worker_ms"]]

static func compass(bearing: float) -> String:
	var names := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	return names[int(roundf(bearing / 45.0)) % 8]

func road_text() -> String:
	if not bool(ground.get("road", false)):
		return "Off the road"
	var e: Dictionary = map.edges[int(ground["edge"])]
	var nm := String(e.get("name", ""))
	if nm != "":
		return nm
	return String(KIND_TEXT.get(e["kind"], e["kind"])).capitalize()

func refresh(dt: float) -> void:
	ttl -= dt
	tview.update(veh.pos)                                # the traffic that is drawn follows the truck
	gps_t -= dt
	if gps_t <= 0.0:                                     # the route guidance is recomputed five times a second
		gps_t = 0.2
		var on_road := bool(ground.get("road", false))
		if not on_road and bool(ground.get("apron", false)):
			gps_info = gps.update_yard(map, veh.pos, veh.yaw, job.apron_edge(veh.pos), gps_goal())
		else:
			gps_info = gps.update(map, veh.pos, veh.yaw, int(ground["edge"]) if on_road else -1, gps_goal())
		if not waypoint.is_empty() and veh.pos.distance_to(waypoint["at"]) < 35.0:
			show_note("You have reached %s    /    the GPS follows your order again" % String(waypoint["name"]))
			waypoint = {}
	var gy := float(ground["y"])
	var pitch_target := float(ground["grade"])
	vis_pitch += (pitch_target - vis_pitch) * (1.0 - exp(-dt * 8.0))
	var focus := Vector3(veh.pos.x, gy, veh.pos.y)
	var orientation := Basis(Vector3.UP, veh.yaw)
	var tilted := orientation * Basis(Vector3.RIGHT, vis_pitch)
	truck.position = focus
	truck.rotation = Vector3(vis_pitch, veh.yaw, 0.0)
	art.set_pose(veh.pitch, veh.roll, veh.sag)
	var which := bench_view if running else view
	var rear_now := rear and not running
	dashboard.visible = which == 1 and not rear_now
	cab3d["root"].visible = which == 1 and not rear_now
	mirrors.update(cam, which == 1 and not rear_now, which == 1 or rear_now)
	CabInterior.set_wheel(cab3d["wheel"], veh.wheel / veh.spec.lock_rad)
	rear_frame.visible = rear_now
	var v := veh.speed
	var ack := veh.ackermann()
	for tire in art.wheels:
		tire.rotation.x -= v * dt / art.tyre_r
		if tire.position.z < 0:
			tire.rotation.y = -(ack.x if tire.position.x < 0 else ack.y)
	if rear_now:
		cam.position = focus + tilted * Vector3(0, 3.9, 5.4)
		cam.look_at(focus + tilted * Vector3(0, 2.4, 40.0))
		cam.fov = 62.0
	else:
		match which:
			0:
				cam.position = focus + tilted * Vector3(0, 6.55, 13.4)
				cam.look_at(focus + tilted * Vector3(0, 1.65, -5.0))
				cam.fov = 54.0
			1:
				cam.position = focus + tilted * (Vector3(0.68, 2.94, -3.38) * art.truck_scale - Vector3(0, veh.sag, 0))
				cam.look_at(focus + tilted * (Vector3(0.68, 2.94, -3.38) * art.truck_scale + Vector3(0, -1.09, -17.62)))
				cam.fov = 65.0
				cam.rotate_object_local(Vector3.RIGHT, veh.pitch * 0.8)
				cam.rotate_object_local(Vector3.BACK, veh.roll * 0.8)
			2:
				cam.position = focus + Vector3(0, 70, 0.08)
				cam.look_at(focus, Vector3.FORWARD)
				cam.fov = 52.0
	Horizon.follow(horizon, cam.position, gy, dt)
	stream.field.update(Vector2(cam.position.x, cam.position.z))
	var minutes := float(BENCH_SCENES[bench_scene]["minutes"]) if running else job.clock.minutes
	sky = rig.apply(minutes, job.day_of_year(job.day()), wx, cam.position)
	rig.follow(focus, veh.yaw, vis_pitch)
	tview.lamps_on = rig.lamps_on
	art.freight.visible = veh.cargo_kg > 0
	var kmh := absf(v) * 3.6
	fps_label.text = "%d FPS     %.1f ms" % [int(Engine.get_frames_per_second()), last_ms]
	info.text = "%s    B Test    G Res" % resolution_text()
	banner.text = note if ttl > 0.0 else report
	if rear_now and ttl <= 0.0:
		banner.text = "REAR VIEW    /    release Z to return"
	var in_cab := which == 1 and not rear_now
	hud.visible = hud_on or running
	for n in bottom_nodes:
		n.visible = not in_cab
	var bearing := fposmod(rad_to_deg(-veh.yaw), 360.0)
	road_label.text = road_text()
	var limit := 0
	if bool(ground.get("road", false)):
		limit = int(map.edges[int(ground["edge"])]["speed_kmh"])
	status.text = "Heading %s %03d    Grade %+.1f %%    Height %d m    %s" % [compass(bearing), roundi(bearing), tan(float(ground["grade"])) * 100.0, roundi(gy),
		("Game speed %d km/h" % limit) if limit > 0 else "Off the road"]
	loadline.text = job.order_text()
	gps_card.visible = not running and not in_cab               # in the cab the GPS is the unit on the dashboard
	var trip := "%s    %s %d C" % [DayNight.clock_text(job.clock.minutes), String(wx["state"]), roundi(float(wx["temp_c"]))]
	gps_card.set_state(gps_info, trip)
	if in_cab:
		(cab3d["gps"] as GpsCard).set_state(gps_info, trip)
		CabInterior.tick(cab3d)
		var raining := float(wx.get("rain", 0.0)) > 0.03
		if raining or wipe > 0.0:
			wipe += dt * 0.75
			if wipe >= 1.0:
				wipe = fposmod(wipe, 1.0) if raining else 0.0
			CabInterior.set_wipers(cab3d, wipe)
	prompt_label.text = "" if running else prompt_text()
	if running:
		guide.text = ""
		task.text = "Warm-up" if bench_time < WARM else "Measuring frame time"
		meter.text = "%.1f s left" % maxf(0.0, WARM + SAMPLE - bench_time)
		controls.text = "Esc   Cancel test      /      Automatic drive through the dhaba junction"
		banner.text = ""
		return
	controls.text = "W Drive  S Brake  A/D Steer  R Reverse  Space Park  Enter Load/Unload/Fuel/Eat  J Order  U Office  M Map  E Employed/Owner  V Rest  Y Traffic  K Save  L Load  C View  Z Rear  H Panels"
	var gear: String = "P" if veh.parked else ("R" if veh.reverse else "D")
	meter.text = "%s    %02d km/h" % [gear, roundi(kmh)]
	var text := guide_text(limit, kmh)
	task.text = text
	guide.text = "%s    /    Day %d    /    wallet %s    /    %s" % [DayNight.clock_text(job.clock.minutes), int(job.clock.minutes / 1440.0) + 1,
		Money.to_text(job.wallet_paise()), "owner-driver" if job.mode == "owner" else "employed driver"]
	if in_cab:
		cab_dash.set_state({
			"kmh": kmh, "rpm": veh.rpm, "gear": veh.gear, "gear_text": gear,
			"wheel": veh.wheel / veh.spec.lock_rad, "fuel": veh.fuel_l / veh.spec.tank_l,
			"rear_load": float(veh.axle_loads()["rear"]) / veh.spec.rear_cap_kg,
			"parked": veh.parked, "reverse": veh.reverse, "slip": veh.slipping or veh.understeer,
			"overload": false, "damage": veh.damage})

func guide_text(limit: int, kmh: float) -> String:
	if ap_on:
		return "Autopilot is driving    /    touch W S A D to take over"
	if veh.parked:
		return "Space releases the parking brake. Then hold W to drive."
	if not bool(ground.get("road", false)) and not bool(ground.get("apron", false)):
		return "Off the road. Steer back onto the tarmac."
	if limit > 0 and kmh > limit * 1.05:
		return "Above the game speed for this road (%d km/h). No fines yet." % limit
	if bool(gps_info.get("ok", false)):
		return "%s    /    keep left" % String(gps_info["text"])
	return "Keep left.    X autopilot    1 2 3 start points    C view"

# The prompt that appears in the middle of the screen while the truck is inside a marked bay.
func prompt_text() -> String:
	var s := job.site_at(veh)
	if s.is_empty():
		return ""
	if not veh.parked or absf(veh.speed) > 0.05:
		return "In the bay    /    press Space to park"
	match String(s["kind"]):
		"fuel":
			return "ENTER    Fill the tank (%s per litre)" % Money.to_text(int(s.get("price", job.cfg.get("fuel", {}).get("price_paise_per_l", 0))))
		"dhaba":
			return "ENTER    Have a meal at the dhaba"
		_:
			if job.contract.is_loaded_state():
				return "ENTER    Unload here" if String(job.offer()["to"]) == String(s["id"]) else "This load goes to %s" % job.dname(String(job.offer()["to"]))
			if job.contract.state == "delivered":
				return "ENTER    Collect the payment"
			if job.market != null and (job.returning_empty or job.home != String(s["id"])):
				return "ENTER    See the orders here"
			if job.returning_empty:
				return "ENTER    Finish the drive back" if String(job.offer()["to"]) == String(s["id"]) else ""
			if String(job.offer()["from"]) != String(s["id"]):
				return ""
			if String(job.offer().get("job", "")) == "":
				return "ENTER    Drive empty to %s    (J another order, U office)" % job.dname(String(job.offer()["to"]))
			return "ENTER    Load:  %s    (J another, U office)" % job.order_text().replace("    /    ", ", ") if job.market != null else "ENTER    Load the truck    (J another order)"
