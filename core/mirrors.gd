extends RefCounted
# Live pictures for the two outside mirrors: a small camera on each side of the truck looks back along its flank. The pictures
# are tiny and take turns (one mirror every few frames), because each one draws the scene again. On the low quality level they
# stay off and the glass shows plain sky over ground.
# The truck's own meshes sit on their own render layer (TRUCK_LAYER). From the driver's seat the main camera leaves that layer
# out, while the mirrors still show the truck's side.
# Callers: road.gd and yard.gd (setup once; update every frame).

const Look = preload("res://core/look.gd")
const TRUCK_LAYER := 1 << 1
const SIZE := {1: Vector2i(120, 252), 2: Vector2i(168, 352)}
const EVERY := {1: 4, 2: 2}                       # frames between two mirror pictures
const REACH := 190.0

var views: Array = []                              # {"vp", "cam", "mats", "side"}
var truck: Node3D
var size := 1.0                      # the truck's drawn size; the mirrors of a small one sit lower and closer
var frame := 0
var level := -1

static func set_layer(n: Node, layer: int) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = layer
	for c in n.get_children():
		set_layer(c, layer)

func setup(scene: Node3D, truck_in: Node3D, mirrors: Array) -> void:
	truck = truck_in
	set_layer(truck, TRUCK_LAYER)
	for m: Dictionary in mirrors:
		var vp := SubViewport.new()
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.positional_shadow_atlas_size = 0
		scene.add_child(vp)
		var cam := Camera3D.new()
		cam.fov = 40.0
		cam.near = 0.15
		cam.far = REACH
		vp.add_child(cam)
		cam.current = true
		for mat: ShaderMaterial in m["mats"]:
			mat.set_shader_parameter("picture", vp.get_texture())
		views.append({"vp": vp, "cam": cam, "mats": m["mats"], "side": 1.0 if bool(m["right"]) else -1.0})

# Call every frame. `showing` is true in the driver's seat.
# Another truck under the driver.
func set_truck(t: Node3D, size_in: float) -> void:
	truck = t
	size = size_in
	set_layer(truck, TRUCK_LAYER)

func update(main: Camera3D, showing: bool, hide_truck: bool) -> void:
	main.cull_mask = 0xFFFFF & ~TRUCK_LAYER if hide_truck else 0xFFFFF
	var want := int(Look.q()["mirrors"])
	if want != level:
		level = want
		frame = 0
		for w: Dictionary in views:
			if want > 0:
				(w["vp"] as SubViewport).size = SIZE[want]
			for mat: ShaderMaterial in w["mats"]:
				mat.set_shader_parameter("live", 0.0)
	if not showing or want == 0:
		return
	var n := int(EVERY[want])
	if frame % n == 0:
		@warning_ignore("integer_division")
		var w: Dictionary = views[(frame / n) % views.size()]
		var side: float = w["side"]
		var cam: Camera3D = w["cam"]
		cam.global_transform = truck.global_transform * Transform3D(Basis(Vector3.UP, PI + side * 0.085) * Basis(Vector3.RIGHT, -0.075), Vector3(side * 1.60, 2.75, -4.15) * size)
		(w["vp"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
		for mat: ShaderMaterial in w["mats"]:
			mat.set_shader_parameter("live", 1.0)
	frame += 1
