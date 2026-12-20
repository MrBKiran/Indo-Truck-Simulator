extends SceneTree
# Visual check helper (not part of the game). Run WITH a display:
#   Godot_v4.8-stable_win64_console.exe --path <project> --script <this file> -- <output folder>
# It plays the yard through a fixed scenario and saves PNG screenshots so the cab, rear view,
# toll plaza and cones can be looked at. It only calls the same functions a player's keys call.

var y
var out := ""

func key(code: int) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = code
	y._unhandled_key_input(e)

func shot(label: String) -> void:
	for i in 4:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out + "/" + label + ".png")
	print("saved ", label, " ", img.get_size())

func move(pos: Vector2, yaw: float, speed: float, throttle: float, steps: int, steer := 0.0) -> void:
	var d = y.drive
	d.veh.pos = pos
	d.veh.yaw = yaw
	d.veh.speed = speed
	d.veh.parked = false
	d.veh.match_gear()
	for i in steps:
		d.step(1.0 / 60.0, throttle, 0.0, steer)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else "."
	y = load("res://yard.tscn").instantiate()
	root.add_child(y)
	y.set_physics_process(false)
	for i in 30:
		await process_frame
	await shot("01_external_start")
	key(KEY_ENTER)
	await shot("02_external_loaded")
	key(KEY_C)
	await shot("03_cab_loaded_parked")
	move(Vector2(-3.5, 40.0), 0.0, 9.0, 0.4, 20, 1.0)
	await shot("04_cab_turning_right")
	key(KEY_C)
	await shot("05_overhead")
	key(KEY_C)
	move(Vector2(-3.5, 14.0), 0.0, 8.0, 0.2, 10)
	await shot("06_external_approach_toll")
	move(Vector2(-3.5, 1.0), 0.0, 8.0, 0.0, 1)
	await shot("07_external_at_toll")
	Input.action_press("rear_view")
	await shot("08_rear_view")
	Input.action_release("rear_view")
	y.act("perf")
	move(Vector2(7.0, 84.0), 0.0, 6.0, 0.3, 1)
	for i in 400:
		y.drive.step(1.0 / 60.0, 0.3, 0.0, 0.0)
		if y.drive.pos.y < 60.0:
			break
	y.art.sync_cones(y.drive.knocked)
	print("knocked ", y.drive.knocked, " stopped at z=", y.drive.pos.y)
	await shot("09_cone_knock_perf_panel")
	y.act("perf")
	move(Vector2(-3.5, -40.0), 0.0, 9.0, 0.2, 25, 1.0)
	await shot("10_external_turning_right")
	y.view = 1
	y.drive.veh.pos = Vector2(-3.5, -60.0)
	y.drive.veh.speed = 0.0
	y.drive.veh.parked = true
	await shot("11_cab_parked_unloaded_empty")
	quit(0)
