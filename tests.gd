extends SceneTree
const Drive = preload("res://drive.gd")
var failures := 0
var checks := 0
func check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",title)
	else:
		print("PASS ",title)

func key(yard, code) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = code
	yard._unhandled_key_input(e)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var y = load("res://yard.tscn").instantiate()
	root.add_child(y)
	await process_frame
	check(y.cam.current and y.truck != null and y.art.wheels.size()==4,"scene and truck")
	key(y,KEY_ENTER)
	check(y.drive.job == 1,"load at A")
	key(y,KEY_SPACE)
	check(not y.drive.parked,"release brake")
	var a = Drive.new()
	a.parked = false
	for tick in 300:
		a.step(1.0/60.0,1,0,0)
		y.drive.step(1.0/60.0,1,0,0)
	check(y.drive.speed < a.speed,"loaded acceleration")
	y.drive.shift()
	check(not y.drive.reverse,"gear interlock")
	var tmp = JSON.parse_string(JSON.stringify(y.drive.save_dict()))
	var resumed = Drive.new()
	check(resumed.restore(tmp) and resumed.job == 1 and resumed.parked and resumed.pos.distance_to(y.drive.pos)<0.02,"save round trip")
	tmp.paid = 900
	check(not resumed.restore(tmp),"reject invalid revenue")
	for tick in 2000:
		var braking = y.drive.pos.y < -91
		y.drive.step(1.0/60.0,0 if braking else 1,1 if braking else 0,0)
		if braking and y.drive.speed == 0:
			break
	check(y.drive.in_bay(Drive.DELIVERY),"arrive at B at 60 Hz")
	check(not y.drive.interact(),"brake interlock")
	key(y,KEY_SPACE)
	key(y,KEY_ENTER)
	check(y.drive.job==2 and y.drive.pay==900 and not y.drive.interact(),"one payment")
	key(y,KEY_R)
	key(y,KEY_SPACE)
	y.drive.step(0.1,1,0,0.5)
	check(y.drive.speed < 0 and y.drive.yaw != 0,"reverse and steer")
	for i in 3:
		key(y,KEY_C)
		y.refresh(0.01)
	check(y.view == 0 and y.truck.visible,"camera cycle")
	key(y,KEY_G)
	check(y.low and y.overlay.scale.x==0.75,"lower resolution layout")
	key(y,KEY_G)
	key(y,KEY_TAB)
	check(y.drive.job == 0 and y.drive.parked,"reset")
	key(y,KEY_B)
	check(y.running,"begin automated run")
	for frame in 1052:
		y.record_frame(y.start_us + int(frame*1000000.0/30.0))
		if not y.running:
			break
	check(not y.running and y.frames.size()==900 and y.drive.job==0,"benchmark timing with synthetic timestamps")
	key(y,KEY_B)
	key(y,KEY_ESCAPE)
	check(not y.running,"benchmark cancellation")
	y.queue_free()
	await process_frame
	print(checks," checks, ",failures," failures")
	quit(1 if failures else 0)
