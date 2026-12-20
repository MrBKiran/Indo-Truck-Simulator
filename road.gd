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
const Horizon = preload("res://core/horizon.gd")
const Controls = preload("res://core/controls.gd")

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
var phys_ms_max := 0.0
var phys_ms_sum := 0.0
var phys_n := 0
var ground := {}
var vis_pitch := 0.0
var closed_note_cell := Vector2i(1 << 30, 1 << 30)

func _ready() -> void:
	Controls.install()
	ring.resize(RING)
	_environment()
	if not map.load_map():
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
	truck = art.make_truck()
	art.freight.visible = false
	stream = RoadStream.new()
	add_child(stream)
	stream.setup(map, world)
	cam = Camera3D.new()
	add_child(cam)
	cam.far = 560.0
	cam.near = 0.10
	cam.current = true
	cab3d = CabInterior.build(cam)
	make_hud()
	spawn("spawn_1")
	refresh(0.0)

func _environment() -> void:
	sun = DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_energy = 1.05
	sun.light_color = Color("fff1d8")
	sun.shadow_enabled = false
	var we := WorldEnvironment.new()
	var env := Environment.new()
	# A sky gradient (deeper blue overhead, pale haze at the horizon) with the sun disc in the light's direction.
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("4b8cc8")
	sky_mat.sky_horizon_color = Color("d6e5e3")
	sky_mat.ground_horizon_color = Color("c9dde0")
	sky_mat.ground_bottom_color = Color("a8b8b0")
	sky_mat.sky_curve = 0.14
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_sky_affect = 0.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff4e4")
	env.ambient_light_energy = 0.62
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color("c9dde0")
	env.fog_depth_begin = 220.0
	env.fog_depth_end = 520.0
	env.fog_depth_curve = 1.4
	we.environment = env
	add_child(we)
	horizon = Horizon.build(self)

# ---------------------------------------------------------------- placing the truck
# Puts the truck on a route at `s` metres from its start, facing along it, and loads the cells around it.
func place_on(via: Array, s: float, v: float) -> bool:
	var r := map.route_via(via)
	if not r["ok"]:
		return false
	var plan := map.drive_plan(r["steps"])
	var pp := RoadMap.plan_point(plan, s)
	RoadGround.place(map, veh, pp["p"], pp["t"])
	veh.speed = v
	veh.fuel_l = veh.spec.start_l
	if v > 0.0:
		veh.match_gear()
	else:
		veh.gear = 1
	veh.damage = 0.0
	ap_on = false
	closed_note_cell = Vector2i(1 << 30, 1 << 30)
	ground = RoadGround.apply(map, veh, wet, TOP_MPS)
	vis_pitch = float(ground["grade"])
	stream.unload_all()
	stream.load_now(veh.pos, 1)
	return true

func spawn(key: String) -> void:
	var sp: Dictionary = SPAWNS[key]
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
	var frame := CabHud.new()
	frame.layer = "frame"
	dashboard.add_child(frame)
	cab_dash = CabHud.new()
	cab_dash.layer = "dash"
	dashboard.add_child(cab_dash)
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
	title_label = caption(hud, 41, 25, 420, 25, "INDO TRUCK SIMULATOR   /   NH 48 PILOT, SIRA", 15, "ffbf5c")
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
	credits_panel = panel(overlay, 140, 120, 1000, 440, "102c37f8")
	credits_text = caption(credits_panel, 20, 14, 960, 412, map.credits if map.ok else "", 15, "e8f2ef")
	credits_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	credits_text.clip_text = false
	credits_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	credits_panel.visible = false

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

func handle_event(event: InputEvent) -> void:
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
		if action == "quit":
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
		"reset", "spawn_1":
			spawn("spawn_1")
		"spawn_2", "spawn_3":
			spawn(action)
		"autopilot":
			toggle_autopilot()
		"road_load":
			veh.cargo_kg = 0 if veh.cargo_kg > 0 else CARGO_KG
			art.freight.visible = veh.cargo_kg > 0
			show_note("Loaded: %d kg    /    slower to accelerate and to stop" % veh.cargo_kg if veh.cargo_kg > 0 else "Empty truck")
		"wet":
			wet = not wet
			show_note("Wet road    /    less grip, longer stops" if wet else "Dry road")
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
			else:
				stream.unload_all()
				get_tree().quit()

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
	if veh == null:
		return
	var t0 := Time.get_ticks_usec()
	var throttle := 0.0
	var brake := 0.0
	var steer := 0.0
	if ap_on:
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
	ground = RoadGround.apply(map, veh, wet, TOP_MPS)
	for e in veh.drain_events():
		if e["kind"] == "impact":
			show_note("Impact at %d km/h    /    Damage %d%%" % [roundi(float(e["speed"]) * 3.6), roundi(veh.damage * 100.0)])
	_closure_warning()
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	phys_ms = ms
	phys_ms_max = maxf(phys_ms_max, ms)
	phys_ms_sum += ms
	phys_n += 1

# The compiled terrain ends at the corridor buffer; the truck cannot leave it.
func _keep_inside_map() -> void:
	var x1 := map.t_x0 + (map.t_nx - 1) * map.t_step - 12.0
	var z1 := map.t_z0 + (map.t_nz - 1) * map.t_step - 12.0
	var p := veh.pos
	var c := Vector2(clampf(p.x, map.t_x0 + 12.0, x1), clampf(p.y, map.t_z0 + 12.0, z1))
	if c != p:
		veh.pos = c
		veh.speed = 0.0
		show_note("End of the pilot map")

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
			show_note("Road closed ahead    /    this road ends in the pilot map")
			return

# ---------------------------------------------------------------- benchmark (same protocol as the yard)
func start_bench(which := "junction") -> void:
	bench_name = which
	var b: Dictionary = BENCH_ROUTES[which]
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

func stop_bench(text: String) -> void:
	running = false
	ap_on = false
	report = ""
	show_note(text)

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
	truck.visible = which != 1 and not rear_now
	dashboard.visible = which == 1 and not rear_now
	cab3d["root"].visible = which == 1 and not rear_now
	CabInterior.set_wheel(cab3d["wheel"], veh.wheel / veh.spec.lock_rad)
	rear_frame.visible = rear_now
	var v := veh.speed
	var ack := veh.ackermann()
	for tire in art.wheels:
		tire.rotation.x -= v * dt / 0.51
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
				cam.position = focus + tilted * Vector3(0.68, 2.94 - veh.sag, -3.38)
				cam.look_at(focus + tilted * Vector3(0.68, 1.85, -21.0))
				cam.fov = 65.0
				cam.rotate_object_local(Vector3.RIGHT, veh.pitch * 0.8)
				cam.rotate_object_local(Vector3.BACK, veh.roll * 0.8)
			2:
				cam.position = focus + Vector3(0, 70, 0.08)
				cam.look_at(focus, Vector3.FORWARD)
				cam.fov = 52.0
	Horizon.follow(horizon, cam.position, gy, dt)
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
	status.text = "Heading %s %03d    Grade %+.1f %%    Height %d m" % [compass(bearing), roundi(bearing), tan(float(ground["grade"])) * 100.0, roundi(gy)]
	if limit > 0:
		loadline.text = "Game speed for this road %d km/h (not a legal limit)%s" % [limit, "     WET" if wet else ""]
	else:
		loadline.text = "Off the road: the truck is limited to a crawl"
	if running:
		guide.text = ""
		task.text = "Warm-up" if bench_time < WARM else "Measuring frame time"
		meter.text = "%.1f s left" % maxf(0.0, WARM + SAMPLE - bench_time)
		controls.text = "Esc   Cancel test      /      Automatic drive through the dhaba junction"
		banner.text = ""
		return
	controls.text = "W Drive   S Brake   A/D Steer   R Reverse   Space Park   C View   Z Rear   X Autopilot   T Load   1 2 3 Spawn   H Panels   F3 Perf   N Yard   Esc Exit"
	var gear: String = "P" if veh.parked else ("R" if veh.reverse else "D")
	meter.text = "%s    %02d km/h" % [gear, roundi(kmh)]
	var text := guide_text(limit, kmh)
	task.text = text
	guide.text = text if in_cab else ""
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
	if not bool(ground.get("road", false)):
		return "Off the road. Steer back onto the tarmac."
	if limit > 0 and kmh > limit * 1.05:
		return "Above the game speed for this road (%d km/h). No fines yet." % limit
	return "Keep left.    X autopilot    1 2 3 start points    C view"
