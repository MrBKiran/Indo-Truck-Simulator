extends SceneTree
# Picture check of junctions and roadside objects (not part of the game): a free camera above and beside chosen nodes.
#   Godot --path . --position -3000,50 --script res://tools/survey_shot.gd -- <output folder> [node id ...]
# Without node ids it takes a spread of junctions: town, side roads, slip roads.

var r
var out := "."

func _initialize() -> void:
	call_deferred("run")

func snap(label: String) -> void:
	for i in 4:
		await process_frame
	r.ttl = 0.0
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + label + ".png")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else "."
	r = load("res://road.tscn").instantiate()
	r.save_path = "user://shot_save.json"
	r.auto_path = "user://shot_auto.json"
	root.add_child(r)
	for i in 5:
		await process_frame
	r.job.clock.minutes = 600.0
	var ids: Array = Array(args).slice(1)
	if ids.is_empty():
		var by := {}
		for e: Dictionary in r.map.edges:
			for n in [e["from"], e["to"]]:
				if not by.has(n):
					by[n] = []
				by[n].append(e["kind"])
		var seen := {}
		for n in by:
			var k: Array = by[n].duplicate()
			k.sort()
			var sig := ",".join(PackedStringArray(k))
			if k.size() >= 3 and int(seen.get(sig, 0)) < 2:
				seen[sig] = int(seen.get(sig, 0)) + 1
				ids.append(n)
	for id: String in ids:
		var p := Vector3.ZERO
		var t := Vector2.RIGHT
		for e: Dictionary in r.map.edges:
			var pts: PackedVector3Array = e["pts"]
			if e["from"] == id:
				p = pts[0]
				t = Vector2(pts[1].x - pts[0].x, pts[1].z - pts[0].z).normalized()
			elif e["to"] == id:
				p = pts[pts.size() - 1]
				t = Vector2(p.x - pts[pts.size() - 2].x, p.z - pts[pts.size() - 2].z).normalized()
		r.place_at(p - Vector3(t.x, 0.0, t.y) * 25.0, t, 0.0)
		r.veh.parked = true
		r.stream.load_now(r.veh.pos, 1)
		for i in 3:
			await process_frame
		r.set_process(false)
		r.overlay.visible = false
		for n in r.cam.get_children():
			if n is Node3D:
				n.visible = false
		r.cam.global_position = p + Vector3(0.0, 48.0, 0.1)
		r.cam.look_at(p, Vector3(t.x, 0.0, t.y))
		await snap("top_" + id)
		r.cam.global_position = p - Vector3(t.x, 0.0, t.y) * 24.0 + Vector3(0.0, 6.0, 0.0)
		r.cam.look_at(p + Vector3(0.0, 0.5, 0.0))
		await snap("eye_" + id)
		r.set_process(true)
	print("shots of ", ids)
	quit()
