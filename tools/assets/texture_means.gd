extends SceneTree
# Writes textures/means.json: the average colour (linear light) of every photo texture, which core/look.gd divides by so
# that soil and grass appear in the colour data/regions.json asks for. Run after build_textures.gd:
#   Godot --headless --path . --script res://tools/assets/texture_means.gd

func _initialize() -> void:
	var out := {}
	for f in DirAccess.get_files_at("res://textures"):
		if not f.ends_with(".jpg") or f.ends_with("_n.jpg"):
			continue
		var im := Image.load_from_file(ProjectSettings.globalize_path("res://textures/" + f))
		im.convert(Image.FORMAT_RGB8)
		var s := Vector3.ZERO
		var n := 0
		for y in range(0, im.get_height(), 7):
			for x in range(0, im.get_width(), 7):
				var c := im.get_pixel(x, y).srgb_to_linear()
				s += Vector3(c.r, c.g, c.b)
				n += 1
		s /= float(n)
		out[f.get_basename()] = [snappedf(s.x, 0.0001), snappedf(s.y, 0.0001), snappedf(s.z, 0.0001)]
	var w := FileAccess.open("res://textures/means.json", FileAccess.WRITE)
	w.store_string(JSON.stringify(out, "\t") + "\n")
	w.close()
	print(out)
	quit()
