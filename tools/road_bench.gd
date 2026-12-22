extends SceneTree
# Windowed benchmark driver for the Phase 2 road. Run WITH a display (not --headless):
#   Godot_v4.8-stable_win64_console.exe --path <project> --script res://tools/road_bench.gd -- [low] [highway] [cab]
#                                                                                              [traffic=low|medium|high] [scene=night|rain]
# It opens the road scene, waits until the cells around the truck are loaded, optionally switches to 960x540
# (key G), then runs the scene's own 35 s test (5 s warm-up + 30 s measured, automatic driving). "junction"
# (default) drives through the slip road and the dhaba; "highway" cruises along the northbound carriageway.
# "town" drives the main road through Sira (30 km map only); "pilot" uses the 3.65 km map of the older measurements.
# "cab" renders from the driver's seat (the view the game opens in) instead of the chase view.
# It prints one RESULT line and one STREAM line. It does not change the benchmark itself.

var r

func key(code: int) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = code
	r._unhandled_key_input(e)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var low := "low" in args
	var which := "highway" if "highway" in args else ("town" if "town" in args else "junction")
	r = load("res://road.tscn").instantiate()
	if "pilot" in args:
		r.map_dir = "res://map/nh48_sira/"          # the 3.65 km map the older numbers were measured on
	r.save_path = "user://bench_save.json"
	r.auto_path = "user://bench_auto.json"
	root.add_child(r)
	if "cab" in args:
		r.bench_view = 1                  # measure from the driver's seat instead of the chase view
	# Phase 3 options. The default test is the Phase 2 one: dry 10:30 sun, no traffic, so the numbers stay comparable.
	for a: String in args:
		if a.begins_with("traffic="):
			r.bench_traffic = a.substr(8)         # off | low | medium | high
		elif a.begins_with("scene="):
			r.bench_scene = a.substr(6)           # day | night | rain
	for i in 45:
		await process_frame
	if low:
		key(KEY_G)
		for i in 15:
			await process_frame
	r.start_bench(which)
	var waited := 0
	while not r.stream.ready_within(r.veh.pos, r.STREAM_RING) and waited < 600:
		await process_frame
		waited += 1
	r.start_bench(which)                   # restart the clock now that the ring is loaded
	var t0 := Time.get_ticks_msec()
	while r.running and Time.get_ticks_msec() - t0 < 120000:
		await process_frame
	var fr: Array = r.frames.duplicate()
	fr.sort()
	var n := fr.size()
	var med := 0.0
	var p99 := 0.0
	var mx := 0.0
	var sum := 0.0
	var over33 := 0
	var over50 := 0
	for f in fr:
		sum += f
		if f > 33.4:
			over33 += 1
		if f > 50.0:
			over50 += 1
	if n > 0:
		med = fr[n / 2]
		p99 = fr[ceili(0.99 * n) - 1]
		mx = fr[n - 1]
	var dsum := 0.0
	var dmax := 0.0
	for d in r.bench_draw:
		dsum += d
		dmax = maxf(dmax, d)
	var psum := 0.0
	var pmax := 0.0
	for p in r.bench_prim:
		psum += p
		pmax = maxf(pmax, p)
	var nd := maxi(r.bench_draw.size(), 1)
	print("DRIVE metres_from_start=%.0f end_speed_kmh=%.0f crashed=%s" % [r.bench_from.distance_to(r.veh.pos), r.veh.speed * 3.6, r.veh.damage > r.bench_damage + 0.0001])
	print("RESULT scene=", which, " mode=", "540p" if low else "720p", " traffic=", r.bench_traffic, " sky=", r.bench_scene, " frames=", n,
		" avg_fps=%.1f" % (1000.0 * n / maxf(sum, 0.001)),
		" median_ms=%.1f p95_report=[%s] p99_ms=%.1f max_ms=%.1f over33ms=%d over50ms=%d" % [med, r.report, p99, mx, over33, over50])
	print("RENDER draw_calls_avg=%.0f draw_calls_max=%.0f primitives_avg=%.0f primitives_max=%.0f static_mem_mb=%.0f" % [
		dsum / nd, dmax, psum / nd, pmax, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])
	var st: Dictionary = r.stream.stats
	print("STREAM cells_loaded=%d built=%d freed=%d max_apply_ms=%.1f max_worker_ms=%.1f physics_ms_avg=%.2f physics_ms_max=%.2f" % [
		r.stream.loaded.size(), st["built"], st["freed"], st["max_apply_ms"], st["max_worker_ms"],
		r.phys_ms_sum / maxf(float(r.phys_n), 1.0), r.phys_ms_max])
	print("RENDERER ", RenderingServer.get_video_adapter_name(), " | ", RenderingServer.get_video_adapter_api_version(), " | ", OS.get_name())
	quit(0)
