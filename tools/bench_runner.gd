extends SceneTree
# Windowed benchmark driver. Run WITH a display (not --headless):
#   Godot_v4.8-stable_win64_console.exe --path <project> --script <this file> -- [low]
# It opens the yard, optionally switches to 960x540 (key G), presses B and waits
# for the 35 s run (5 s warm-up + 30 s measured). It prints one RESULT line.
# This script only presses the same keys a player would press. It does not
# change the benchmark itself.

var y

func key(code: int) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = code
	y._unhandled_key_input(e)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var low := "low" in args
	y = load("res://yard.tscn").instantiate()
	root.add_child(y)
	for i in 45:
		await process_frame
	if low:
		key(KEY_G)
		for i in 15:
			await process_frame
	key(KEY_B)
	var t0 := Time.get_ticks_msec()
	while y.running and Time.get_ticks_msec() - t0 < 90000:
		await process_frame
	var fr: Array = y.frames.duplicate()
	fr.sort()
	var n := fr.size()
	var med := 0.0
	var p99 := 0.0
	var mx := 0.0
	var sum := 0.0
	var over33 := 0
	for f in fr:
		sum += f
		if f > 33.4:
			over33 += 1
	if n > 0:
		med = fr[n / 2]
		p99 = fr[ceili(0.99 * n) - 1]
		mx = fr[n - 1]
	print("RESULT mode=", "540p" if low else "720p", " frames=", n,
		" avg_fps=%.1f" % (1000.0 * n / maxf(sum, 0.001)),
		" median_ms=%.1f p95_report=[%s] p99_ms=%.1f max_ms=%.1f over33ms=%d" % [med, y.report, p99, mx, over33])
	print("RENDERER ", RenderingServer.get_video_adapter_name(), " | ",
		RenderingServer.get_video_adapter_api_version(), " | ", OS.get_name())
	quit(0)
