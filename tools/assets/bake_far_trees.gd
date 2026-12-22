extends SceneTree
# Photographs every tree of core/plants.gd once, from the side, into textures/far_trees.png (4 x 4 pictures of 256 pixels).
# The game shows these pictures for trees further away than Look's near_r. It needs a real window (a small one, for about
# two seconds) because Godot cannot draw 3D without one. Run it again after changing a tree:
#   Godot --path . --position 40,40 --resolution 200x120 --script res://tools/assets/bake_far_trees.gd
# and then import:  Godot --headless --path . --import

const Plants = preload("res://core/plants.gd")
const Look = preload("res://core/look.gd")
const BuildTextures = preload("res://tools/assets/build_textures.gd")
const N := 512

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(N, N)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0, 0, 0, 0)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color.WHITE
	we.environment.ambient_light_energy = 1.0
	vp.add_child(we)
	for g: String in ["amb_up", "amb_down"]:                   # even white light, no haze: the game lights the pictures itself
		RenderingServer.global_shader_parameter_set(g, Vector3.ONE)
	RenderingServer.global_shader_parameter_set("haze_d", Vector4(9000.0, 10000.0, 1.0, 0.0))
	var atlas := Image.create(1024, 1024, false, Image.FORMAT_RGBA8)
	for i in Plants.TREES.size():
		var s: String = Plants.TREES[i]
		var mi := MeshInstance3D.new()
		mi.mesh = Plants.mesh(s)
		var mat := Look.plant(Plants.bark_of(s))
		mat.set_shader_parameter("near_r", 1000.0)
		mat.set_shader_parameter("wind", 0.0)
		mat.set_shader_parameter("leaf_gain", 1.0)
		mat.set_shader_parameter("bark_gain", 0.42 / 1.7)      # far.gdshader multiplies the whole picture by its leaf_gain of 1.7
		mi.material_override = mat
		vp.add_child(mi)
		var size := float(Plants.PICTURE_M[s])
		cam.size = size
		cam.position = Vector3(0, size * 0.5, 40)
		cam.current = true
		for k in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var im := vp.get_texture().get_image()
		im.convert(Image.FORMAT_RGBA8)
		im.resize(256, 256, Image.INTERPOLATE_LANCZOS)
		for y in 256:
			for x in 256:
				var c := im.get_pixel(x, y)
				if c.a > 0.02:                                  # undo the black mixed into half-covered pixels
					im.set_pixel(x, y, Color(minf(c.r / c.a, 1.0), minf(c.g / c.a, 1.0), minf(c.b / c.a, 1.0), c.a))
		atlas.blit_rect(im, Rect2i(0, 0, 256, 256), Vector2i((i % 4) * 256, (i / 4) * 256))
		mi.queue_free()
	atlas.save_png("res://textures/far_trees.png")
	BuildTextures._import_file("far_trees.png", 2)
	print("far trees photographed")
	quit()
