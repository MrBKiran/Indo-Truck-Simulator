extends Node3D
# The practice yard: scene, camera, HUD, input, saves and the 35 s benchmark.
# Rules live in drive.gd and core/*. This file only reads input, draws, and talks to the save files.

const Drive = preload("res://drive.gd")
const Art = preload("res://art.gd")
const Look = preload("res://core/look.gd")
const SkyRig = preload("res://core/sky_rig.gd")
const Horizon = preload("res://core/horizon.gd")
const YARD_MINUTES := 580.0                 # the yard is always at 9:40 on a clear morning
const CabHud = preload("res://cab_hud.gd")
const CabInterior = preload("res://core/cab_interior.gd")
const Mirrors = preload("res://core/mirrors.gd")
const Controls = preload("res://core/controls.gd")
const SaveStore = preload("res://core/save_store.gd")
const Money = preload("res://core/money.gd")
const SAVE := "user://yard.json"
const AUTOSAVE := "user://autosave.json"
const WARM := 5.0
const SAMPLE := 30.0
const RING := 120

var drive: Drive = Drive.new()
var art = Art.new()
var truck: Node3D
var cam: Camera3D
var overlay: Control
var dashboard: Control
var cab3d := {}                     # the 3D cab interior (core/cab_interior.gd), a child of the camera
var rear_frame: Control
var cab_dash: Control
var mirrors = Mirrors.new()
var controls: Label
var info: Label
var job_label: Label
var task: Label
var meter: Label
var fps_label: Label
var banner: Label
var status: Label
var loadline: Label
var task_top: Label
var perf_label: Label
var perf_panel: Control
var bottom_nodes: Array[Control] = []
var hud: Control                    # the info panels as a group; hidden until H (or while the 35 s test runs)
var hud_on := false                 # what H toggles
var hud_hint: Label                 # the small reminder in the bottom left corner
var note := ""
var ttl := 0.0
var low := false
var view := 0
var rear := false
var wet := false
var perf_on := false
var running := false
var start_us := 0
var prev_us := 0
var frames: Array[float] = []
var report := ""
var bench_z := 0.0
var bench_time := 0.0
var ring := PackedFloat32Array()
var ring_i := 0
var rig := SkyRig.new()
var ring_n := 0
var stats_t := 0.0
var last_ms := 0.0
var autosave_due := false
var autosave_wait := 0.0

func _ready() -> void:
	Controls.install()
	ring.resize(RING)
	Look.month = 0
	Look.set_region(Look.region_for_map("nh48_sira"))
	truck = art.build(self)
	Look.apply_quality(Look.quality, art.light[0], get_viewport())
	rig.setup(self, art.light[0], art.light[1], art.light[2], art.horizon)
	cam = Camera3D.new()
	add_child(cam)
	cam.far = 560.0
	cam.near = 0.10
	cam.current = true
	cab3d = CabInterior.build(cam)
	mirrors.setup(self, truck, cab3d["mirrors"])
	make_hud()
	bind_world()
	refresh(0.0)

# Connects the current run to the yard's collision world and redraws the cones to match.
func bind_world() -> void:
	art.reset_props()
	drive.attach_world(art.world)
	drive.veh.set_surface(wet)
	art.sync_cones(drive.knocked)

func panel(host: Node, x: int, y: int, w: int, h: int, col: String) -> ColorRect:
	var a := ColorRect.new()
	host.add_child(a)
	a.color = Color(col)
	a.position = Vector2(x,y)
	a.size = Vector2(w,h)
	return a

func caption(host: Node, x: int, y: int, w: int, h: int, s: String, sz: int, col: String, center := false) -> Label:
	var a := Label.new()
	host.add_child(a)
	a.add_theme_font_size_override("font_size",sz)
	a.add_theme_color_override("font_color",Color(col))
	a.text = s
	a.position = Vector2(x,y)
	a.size = Vector2(w,h)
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
	overlay.size = Vector2(1280,720)
	# Cab view: a drawn right-hand-drive cab. The frame is static; the dash redraws each frame.
	dashboard = Control.new()
	overlay.add_child(dashboard)
	dashboard.size = overlay.size
	dashboard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cab_dash = cab3d["panel"]                         # the gauges are part of the 3D cab
	# Rear view bezel.
	rear_frame = CabHud.new()
	rear_frame.layer = "rear"
	overlay.add_child(rear_frame)
	rear_frame.visible = false
	# The info panels (title, job, wallet, speed, controls) sit in one group that H shows and hides. They start hidden
	# so the yard fills the screen; the 35 s test turns them on while it runs, because its countdown is in them.
	hud = Control.new()
	overlay.add_child(hud)
	hud.size = overlay.size
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.visible = false
	panel(hud,20,18,446,85,"102c37f2")
	panel(hud,20,18,6,85,"ffb349")
	caption(hud,41,25,398,25,"INDO TRUCK SIMULATOR    /    PRACTICE YARD",15,"ffbf5c")
	job_label = caption(hud,41,48,420,43,"",24,"fff7df")
	panel(hud,480,18,490,85,"102c37ee")
	status = caption(hud,494,20,466,26,"",17,"dce9e5")
	loadline = caption(hud,494,44,466,24,"",15,"9fd8c9")
	task_top = caption(hud,494,68,466,28,"",15,"fffaea")
	panel(hud,990,18,270,85,"102c37ee")
	fps_label = caption(hud,1009,23,235,35,"",19,"71e1cb",true)
	info = caption(hud,1009,58,235,30,"",15,"dce9e5",true)
	perf_panel = panel(overlay,990,108,270,96,"102c37ee")
	perf_label = caption(perf_panel,10,4,254,88,"",13,"b9ddd3")
	perf_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	perf_panel.visible = false
	bottom_nodes.append(panel(hud,22,582,1236,114,"112b36f5"))
	bottom_nodes.append(panel(hud,22,582,1236,3,"42cfb2"))
	meter = caption(hud,42,591,283,53,"",28,"ffbf5c")
	task = caption(hud,325,590,910,52,"",20,"fffaea")
	controls = caption(hud,40,640,1200,47,"",16,"c5e5e0",true)
	bottom_nodes.append(meter)
	bottom_nodes.append(task)
	bottom_nodes.append(controls)
	hud_hint = caption(overlay,22,698,320,20,"H   Show the info panels",12,"e8f2ef")
	hud_hint.add_theme_color_override("font_outline_color",Color("12212d"))
	hud_hint.add_theme_constant_override("outline_size",4)
	banner = caption(overlay,175,121,930,49,"",20,"fff7d1",true)
	banner.add_theme_color_override("font_outline_color",Color("12212d"))
	banner.add_theme_constant_override("outline_size",7)

func show_note(s: String) -> void:
	note = s
	ttl = 3.0

# ---------------------------------------------------------------- input
# Keys arrive here first (the starter's entry point, which the tests and the benchmark runner call directly).
func _unhandled_key_input(event: InputEvent) -> void:
	handle_event(event)

# Controller buttons arrive here. Keys were already handled above, so they are skipped.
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
			running = false
			report = ""
			show_note("Drive test cancelled")
		return
	act(action)

func act(action: String) -> void:
	match action:
		"interact":
			if drive.interact():
				show_note(drive.last_result["text"])
			elif drive.job == 2:
				show_note("This delivery is already paid    /    Tab starts a new practice run")
			else:
				show_note(drive.last_result["text"])
		"park":
			drive.parked = not drive.parked
		"reverse":
			drive.shift()
			if absf(drive.speed) > 0.05 and drive.reverse != (drive.speed < 0.0):
				show_note("Stop completely before changing direction")
		"camera":
			view = (view + 1) % 3
		"cargo_forward":
			move_cargo(-Drive.CARGO_STEP_MM)
		"cargo_back":
			move_cargo(Drive.CARGO_STEP_MM)
		"reset":
			drive = Drive.new()
			bind_world()
			report = ""
			view = 0
			show_note("Practice reset    /    Your saved slot is unchanged")
		"bench":
			start_test()
		"resolution":
			low = not low
			get_window().content_scale_size = Vector2i(960,540) if low else Vector2i(1280,720)
			overlay.scale = Vector2.ONE * (0.75 if low else 1.0)
			report = ""
			show_note("Internal resolution changed")
		"save":
			if drive.parked and absf(drive.speed) < 0.05:
				save_slot()
			else:
				show_note("Stop with the parking brake applied before saving")
		"load":
			load_slot(SAVE, "Practice")
		"load_auto":
			load_slot(AUTOSAVE, "Autosave")
		"perf":
			perf_on = not perf_on
			perf_panel.visible = perf_on
			if perf_on:
				update_perf_panel()
		"hud":
			hud_on = not hud_on
			hud.visible = hud_on or running
			hud_hint.text = "H   Hide the info panels" if hud_on else "H   Show the info panels"
		"wet":
			wet = not wet
			drive.veh.set_surface(wet)
			show_note("Wet road    /    less grip, longer stops" if wet else "Dry road")
		"scene":
			# Phase 2: the NH 48 pilot road. The yard run and its saves are not touched.
			get_tree().change_scene_to_file("res://road.tscn")
		"quit":
			if report != "":
				report = ""
			elif OS.has_feature("web"):
				show_note("Press K to save, then close this browser tab")
			else:
				get_tree().quit()

func move_cargo(delta_mm: int) -> void:
	if drive.adjust_cargo(delta_mm):
		var r := drive.axle_report()
		show_note("Load %.2f m behind the front axle    /    Front %s kg    Rear %s kg    %s" % [
			drive.contract.cargo_pos_mm / 1000.0, Money.group_indian(r["front"]), Money.group_indian(r["rear"]),
			"OK" if r["ok_load"] else "AXLE OVERLOAD"])
	else:
		show_note("The load can only be moved at pickup, before loading")

# ---------------------------------------------------------------- saves
func save_slot(path := SAVE, label := "Practice") -> void:
	var r := SaveStore.write(path, drive.save_dict())
	show_note("%s saved" % label if r["ok"] else "Could not save: %s" % r["error"])

func load_slot(path := SAVE, label := "Practice") -> void:
	var r := SaveStore.read(path)
	if not r["ok"]:
		if r["error"] == "no save found":
			show_note("No %s save yet" % label.to_lower())
		else:
			show_note("%s save is damaged: %s" % [label, r["error"]])
		return
	if drive.restore(r["payload"]):
		bind_world()
		report = ""
		show_note("%s restored%s    /    Parking brake applied" % [label, " from the backup copy" if r["recovered"] else ""])
	else:
		show_note("Save rejected: %s" % drive.restore_error)

func autosave() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var r := SaveStore.write(AUTOSAVE, drive.save_dict())
	if not r["ok"]:
		show_note("Autosave failed: %s" % r["error"])

func _physics_process(dt: float) -> void:
	if running:
		return
	drive.step(dt, Controls.throttle(), Controls.brake(), Controls.steer())
	for e in drive.drain_events():
		match e["kind"]:
			"loaded", "paid":
				autosave_due = true
				autosave_wait = 99.0
			"toll":
				show_note("Toll %s paid by the %s    /    Receipt %s" % [Money.to_text(e["fee_paise"]), "employer" if e["payer"] == "employer" else "owner", e["receipt"]])
				autosave_due = true
				autosave_wait = 0.0
			"soft_hit":
				art.sync_cones(drive.knocked)
				show_note("Cone knocked over")
			"impact":
				show_note("Impact at %d km/h    /    Damage %d%%" % [roundi(float(e["speed"]) * 3.6), roundi(drive.veh.damage * 100.0)])
	if autosave_due:
		autosave_wait += dt
		if absf(drive.speed) < 0.1 or autosave_wait > 5.0:
			autosave_due = false
			autosave()

# ---------------------------------------------------------------- benchmark (unchanged behaviour)
func start_test() -> void:
	frames.clear()
	report = ""
	ttl = 0.0
	running = true
	prev_us = 0
	start_us = Time.get_ticks_usec()
	bench_time = 0.0
	bench_z = 106.0

func resolution_text() -> String:
	return "960 x 540" if low else "1280 x 720"

func record_frame(now: int) -> void:
	bench_time = float(now - start_us)/1000000.0
	bench_z = 106.0 - minf(bench_time/(WARM+SAMPLE),1.0)*212.0
	if bench_time >= WARM:
		if prev_us != 0:
			frames.append(float(now - prev_us)/1000.0)
		prev_us = now
	if bench_time >= WARM+SAMPLE:
		running = false
		if frames.is_empty():
			report = "Insufficient frames. Repeat the test."
			return
		var sum := 0.0
		var slow := 0
		for f in frames:
			sum += f
			if f > 100.0:
				slow += 1
		frames.sort()
		var idx := ceili(0.95*frames.size())-1
		report = "%s     /     %.1f fps avg     /     p95 %.1f ms     /     %d over 100 ms" % [resolution_text(),1000.0*frames.size()/sum,frames[idx],slow]
		if DisplayServer.get_name() == "headless":
			report = "Headless check only. Display speed unavailable."
		else:
			var f := FileAccess.open("user://last_run.txt",FileAccess.WRITE)
			if f != null:
				f.store_line(report)
				f.close()
		print(report)

# ---------------------------------------------------------------- frame loop
func _process(dt: float) -> void:
	if running:
		record_frame(Time.get_ticks_usec())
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

# Frame-time statistics over the last RING frames, plus a few renderer counters.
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
	perf_label.text = "Last %d frames (ms)\navg %.1f   p95 %.1f   max %.1f\nDraw calls %d    Objects %d\nPrimitives %d    Memory %.0f MB" % [
		s.size(), sum / s.size(), p95, s[s.size() - 1],
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0]

func refresh(dt: float) -> void:
	ttl -= dt
	var veh = drive.veh
	var angle: float = 0.0 if running else drive.yaw
	var focus: Vector3 = Vector3(-3.5,0,bench_z) if running else Vector3(drive.pos.x,0,drive.pos.y)
	var which := 0 if running else view
	var rear_now := rear and not running
	var orientation := Basis(Vector3.UP,angle)
	truck.position = focus
	truck.rotation.y = angle
	art.freight.visible = running or drive.job == 1
	if running:
		art.set_pose(0.0, 0.0, 0.0)
	else:
		art.set_pose(veh.pitch, veh.roll, veh.sag)
		art.freight.position.z = clampf((drive.contract.cargo_pos_mm - 3500) / 1000.0, -1.0, 1.0) * 0.3
	dashboard.visible = which == 1 and not rear_now
	cab3d["root"].visible = which == 1 and not rear_now
	mirrors.update(cam, which == 1 and not rear_now, which == 1 or rear_now)
	CabInterior.set_wheel(cab3d["wheel"], 0.0 if running else veh.wheel / drive.spec.lock_rad)
	rear_frame.visible = rear_now
	var v: float = 212.0/35.0 if running else drive.speed
	var ack: Vector2 = Vector2.ZERO if running else veh.ackermann()
	for tire in art.wheels:
		tire.rotation.x -= v * dt / 0.51
		if tire.position.z < 0:
			# Positive steering is a right turn, which is a negative rotation about the vertical axis.
			tire.rotation.y = -(ack.x if tire.position.x < 0 else ack.y)
	if rear_now:
		cam.position = focus + orientation * Vector3(0,3.9,5.4)
		cam.look_at(focus+orientation*Vector3(0,2.4,40.0))
		cam.fov = 62.0
	else:
		match which:
			0:
				cam.position = focus + orientation * Vector3(0,6.55,13.4)
				cam.look_at(focus+orientation*Vector3(0,1.65,-5.0))
				cam.fov = 54.0
			1:
				cam.position = focus + orientation * Vector3(0.68,2.94 - veh.sag,-3.38)
				cam.look_at(focus+orientation*Vector3(0.68,1.85,-21.0))
				cam.fov = 65.0
				cam.rotate_object_local(Vector3.RIGHT, veh.pitch * 0.8)
				cam.rotate_object_local(Vector3.BACK, veh.roll * 0.8)
			2:
				cam.position = focus + Vector3(0,24,0.08)
				cam.look_at(focus,Vector3.FORWARD)
				cam.fov = 52.0
	art.field.update(Vector2(cam.position.x, cam.position.z))
	Horizon.follow(art.horizon, cam.position, 0.0, dt)
	rig.apply(YARD_MINUTES, 43, {"cloud": 0.15}, cam.position)
	rig.follow(focus, angle, 0.0)
	fps_label.text = "%d FPS     %.1f ms" % [int(Engine.get_frames_per_second()),last_ms]
	info.text = "%s    B Test    G Res" % resolution_text()
	banner.text = note if ttl > 0.0 else report
	if rear_now and ttl <= 0.0:
		banner.text = "REAR VIEW    /    release Z to return"
	var in_cab := which == 1 and not rear_now
	hud.visible = hud_on or running
	for n in bottom_nodes:
		n.visible = not in_cab
	if running:
		job_label.text = "Automatic drive test"
		task.text = "Warm-up" if bench_time < WARM else "Measuring frame time"
		meter.text = "%.1f s left" % maxf(0.0,WARM+SAMPLE-bench_time)
		controls.text = "Esc   Cancel test      /      Your practice delivery is paused"
		banner.text = ""
		status.text = ""
		loadline.text = ""
		task_top.text = ""
		return
	controls.text = "W Drive   S Brake   A/D Steer   R Reverse   Space Park   C View   Z Rear   , . Load position   K Save   L Load   H Panels   F3 Perf   N Road   Tab Reset   Esc Exit"
	var gear: String = "P" if drive.parked else ("R" if drive.reverse else "D")
	meter.text = "%s    %02d km/h" % [gear,roundi(absf(v)*3.6)]
	update_status()
	var text := task_message(angle, v)
	task.text = text
	task_top.text = text if in_cab else ""
	if drive.job == 2:
		job_label.text = "Delivered    /    %s" % Money.to_text(drive.contract.pay_amount())
	else:
		job_label.text = "A   /   Collect 8 t of spares" if drive.job == 0 else "B   /   Deliver 8 t of spares"
	if in_cab:
		CabInterior.tick(cab3d)
		cab_dash.set_state({
			"kmh": absf(v) * 3.6, "rpm": veh.rpm, "gear": veh.gear, "gear_text": gear,
			"wheel": veh.wheel / drive.spec.lock_rad, "fuel": veh.fuel_l / drive.spec.tank_l,
			"rear_load": float(veh.axle_loads()["rear"]) / drive.spec.rear_cap_kg,
			"parked": drive.parked, "reverse": drive.reverse, "slip": veh.slipping or veh.understeer,
			"overload": not drive.axle_report()["ok_load"] if drive.job == 0 else false,
			"damage": veh.damage})

func update_status() -> void:
	var acct := "owner" if drive.contract.mode == "owner" else "driver"
	var s := "%s     Wallet %s" % [drive.clock.text(), Money.to_text(drive.ledger.balance(acct))]
	if drive.toll.seq > 0:
		s += "     Tolls %d" % drive.toll.seq
	if drive.veh.damage > 0.005:
		s += "     Damage %d%%" % roundi(drive.veh.damage * 100.0)
	if wet:
		s += "     WET"
	status.text = s
	if drive.job == 2:
		var l: Dictionary = drive.veh.axle_loads()
		loadline.text = "Empty     Front %s kg     Rear %s kg" % [Money.group_indian(l["front"]), Money.group_indian(l["rear"])]
	else:
		var r := drive.axle_report()
		loadline.text = "Load %.2f m     Front %s kg     Rear %s kg     %s" % [drive.contract.cargo_pos_mm / 1000.0,
			Money.group_indian(r["front"]), Money.group_indian(r["rear"]), "OK" if r["ok_load"] else "AXLE OVERLOAD"]

func task_message(angle: float, v: float) -> String:
	if drive.job == 2:
		return "Press Tab to start another practice run."
	var target: Vector2 = Drive.PICKUP if drive.job == 0 else Drive.DELIVERY
	var local: Vector2 = (target-drive.pos).rotated(angle)
	var distance: float = target.distance_to(drive.pos)
	if drive.in_bay(target):
		if absf(v)>0.05:
			return "Hold S to stop inside the painted bay."
		elif not drive.parked:
			return "Press Space to set the parking brake."
		elif drive.job == 0:
			if not drive.axle_report()["ok_load"]:
				return "That load position overloads an axle. Move it with , and ."
			return "Press Enter to load the truck."
		return "Press Enter to unload and get paid."
	elif drive.parked:
		return "Space releases the brake. Then hold W to drive."
	var where := "ahead" if local.y <= 0 else "behind"
	if distance < 13.0:
		return "Centre and straighten the truck in the bay. C changes view."
	return "Bay %s    /    %d m %s    /    %s" % ["A" if drive.job == 0 else "B",roundi(distance),where,"Brake with S" if distance < 19 else "Follow the left lane"]
