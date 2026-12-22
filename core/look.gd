extends RefCounted
# Everything that decides how the land and built things look: the shared photo-textured materials, the region of India
# (data/regions.json: soil, plants, hills, haze) and the graphics quality levels. One set of materials serves the whole
# game, so changing the region or the weather is a handful of shader settings, not a rebuild of the scene.
# Callers: road.gd and art.gd (scenes), core/road_mat.gd, core/road_stream.gd, core/plant_field.gd, core/sky_rig.gd.

const REGION_FILE := "res://data/regions.json"
const SURFACES := {"concrete": "concrete", "plaster": "plaster", "sheet": "metal_sheet", "tiles": "roof_tiles", "shutter": "shutter", "planks": "planks"}
# near_r: how far real trees are drawn (pictures take over beyond), ground_r: grass and bushes, shadow_m: sun shadows.
const QUALITY := [
	{"name": "low", "msaa": 0, "shadow_m": 0.0, "splits": 1, "near_r": 40.0, "ground_r": 0.0, "mirrors": 0},
	{"name": "medium", "msaa": 1, "shadow_m": 60.0, "splits": 1, "near_r": 65.0, "ground_r": 32.0, "mirrors": 1},
	{"name": "high", "msaa": 2, "shadow_m": 95.0, "splits": 2, "near_r": 100.0, "ground_r": 55.0, "mirrors": 2},
]

static var _mats := {}
static var _regions := {}
static var _means := {}
static var region_id := ""
static var quality := 0 if OS.has_feature("web") else 1       # browsers are slower: they start on low, and F2 raises it
# The browser version lights its surfaces in one pass, without shadows: see ONE_PASS in shaders/sun.gdshaderinc.
static var one_pass := OS.has_feature("web") or OS.get_cmdline_user_args().has("one_pass")
static var _one_pass_code := {}

static func tex(name: String) -> Texture2D:
	for ext: String in [".jpg", ".png", ".webp"]:
		var path := "res://textures/" + name + ext
		if ResourceLoader.exists(path):
			return load(path)
	push_warning("texture %s is missing: run Godot once with --import" % name)
	return null

static func shader(file: String) -> Shader:
	var s: Shader = load("res://shaders/" + file + ".gdshader")
	if not one_pass or not s.code.contains("ambient_light_disabled"):
		return s
	if not _one_pass_code.has(file):
		var v := Shader.new()
		v.code = s.code.replace("ambient_light_disabled", "unshaded").replace('#include "res://shaders/sun.gdshaderinc"', '#define ONE_PASS\n#include "res://shaders/sun.gdshaderinc"')
		_one_pass_code[file] = v
	return _one_pass_code[file]

static func shader_material(key: String, file: String, textures: Dictionary) -> ShaderMaterial:
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = shader(file)
	for u: String in textures:
		m.set_shader_parameter(u, tex(String(textures[u])))
	_mats[key] = m
	return m

# ---------------------------------------------------------------- materials
static func solid() -> ShaderMaterial:
	var t := SURFACES.duplicate()
	t["noise_tex"] = "noise"
	return shader_material("solid", "solid", t)

static func ground() -> ShaderMaterial:
	if _mats.has("ground"):
		return _mats["ground"]
	return _with_region(shader_material("ground", "ground", {"noise_tex": "noise", "relief_tex": "soil_red_n"}))

# sig: mark|metres to the left edge|to the right edge|paved left|paved right (core/road_mat.gd signature)
static func road(sig: String) -> ShaderMaterial:
	var key := "road|" + sig
	if _mats.has(key):
		return _mats[key]
	var m := shader_material(key, "road", {"noise_tex": "noise", "asphalt_tex": "asphalt", "asphalt_far": "asphalt_far", "asphalt_n": "asphalt_n"})
	var p := sig.split("|")
	m.set_shader_parameter("mark", int({"nh": 1, "two_way": 2, "one_way": 2, "edge": 3}.get(p[0], 0)))
	m.set_shader_parameter("w_left", float(p[1]))
	m.set_shader_parameter("w_right", float(p[2]))
	m.set_shader_parameter("paved_left", float(p[3]))
	m.set_shader_parameter("paved_right", float(p[4]))
	return _with_region(m)

# The surface core/junctions.gd lays where roads meet: the same tarmac, driven by its vertex data instead of the strip.
static func junction() -> ShaderMaterial:
	var key := "junction"
	if _mats.has(key):
		return _mats[key]
	var m := shader_material(key, "road", {"noise_tex": "noise", "asphalt_tex": "asphalt", "asphalt_far": "asphalt_far", "asphalt_n": "asphalt_n"})
	m.set_shader_parameter("junction", true)
	m.set_shader_parameter("paved_left", 5.25)
	m.set_shader_parameter("paved_right", 5.25)
	return _with_region(m)

static func plant(bark := "bark") -> ShaderMaterial:
	return _reach("plant_" + bark, "plant", {"leaves": "foliage", "bark": bark}, "near_r")

static func ground_plant() -> ShaderMaterial:
	return _reach("plant_ground", "plant", {"leaves": "foliage", "bark": "bark"}, "ground_r")

static func far_trees() -> ShaderMaterial:
	return _reach("far", "far", {"pictures": "far_trees"}, "near_r")

static func _reach(key: String, file: String, textures: Dictionary, setting: String) -> ShaderMaterial:
	if not _mats.has(key):
		shader_material(key, file, textures).set_shader_parameter("near_r", float(q()[setting]))
	return _mats[key]

# ---------------------------------------------------------------- regions
static func regions() -> Dictionary:
	if _regions.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGION_FILE))
		_regions = d if d is Dictionary else {}
	return _regions

const Season = preload("res://core/season.gd")
static var month := 0                 # the month the land is shown in, 1 to 12; 0 is the plain look of data/regions.json
static var _dressed := {}

static func region(id := "") -> Dictionary:
	if region_id == "":
		region_id = "deccan_red"
	var which := region_id if id == "" else id
	if month == 0:
		return regions()["regions"][which]
	var key := "%s|%d" % [which, month]
	if not _dressed.has(key):
		_dressed[key] = Season.dress(regions()["regions"][which], which, month)
	return _dressed[key]

static func region_for_map(map_id: String) -> String:
	return String(regions()["maps"].get(map_id, "deccan_red"))

static func next_region() -> String:
	var order: Array = regions()["order"]
	return String(order[(order.find(region_id) + 1) % order.size()])

static func set_region(id: String) -> void:
	region_id = id
	for key: String in _mats:
		if key == "ground" or key.begins_with("road|"):
			_with_region(_mats[key])

# A photo's average colour in linear light, from textures/means.json (written by tools/assets/texture_means.gd). The ground
# shader divides by it, so that soil and grass come out in the colour the region asks for.
static func mean_of(texture: String) -> Vector3:
	if _means.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://textures/means.json"))
		_means = d if d is Dictionary else {"-": [0.5, 0.5, 0.5]}
	var m: Array = _means.get(texture, [0.3, 0.3, 0.3])
	return Vector3(float(m[0]), float(m[1]), float(m[2]))

static func lin(h: String) -> Vector3:
	var c := Color(h).srgb_to_linear()
	return Vector3(c.r, c.g, c.b)

static func _with_region(m: ShaderMaterial) -> ShaderMaterial:
	var r := region()
	m.set_shader_parameter("soil_tex", tex(String(r["soil"][0])))
	m.set_shader_parameter("soil_tint", lin(String(r["soil"][1])))
	m.set_shader_parameter("soil_mean", mean_of(String(r["soil"][0])))
	m.set_shader_parameter("cover_tex", tex(String(r["cover"][0])))
	m.set_shader_parameter("cover_tint", lin(String(r["cover"][1])))
	m.set_shader_parameter("cover_mean", mean_of(String(r["cover"][0])))
	m.set_shader_parameter("cover_amount", float(r["cover"][2]))
	m.set_shader_parameter("field_amount", float(r["fields"]))
	for i in 4:
		m.set_shader_parameter("crop_" + String(["a", "b", "c", "d"][i]), lin(String(r["crops"][i])))
	return m

# ---------------------------------------------------------------- weather and quality
static func set_air(wet: float, night: float) -> void:
	for key: String in _mats:
		if key == "ground" or key == "solid" or key.begins_with("road|"):
			_mats[key].set_shader_parameter("wet", wet)
	if _mats.has("solid"):
		_mats["solid"].set_shader_parameter("night", night)
	if _mats.has("cab"):
		_mats["cab"].set_shader_parameter("night", night)

# Where the main camera is: the plant shaders hand over from real trees to pictures at this distance.
static func set_eye(at: Vector2) -> void:
	for key: String in _mats:
		if key.begins_with("plant_") or key == "far":
			_mats[key].set_shader_parameter("eye", at)

static func q() -> Dictionary:
	return QUALITY[quality]

# Applies a quality level to a scene's sun and window; the plant field reads q() itself.
static func apply_quality(level: int, sun: DirectionalLight3D, view: Viewport) -> void:
	quality = clampi(level, 0, QUALITY.size() - 1)
	var d := q()
	view.msaa_3d = ([Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X] as Array)[int(d["msaa"])]
	sun.shadow_enabled = float(d["shadow_m"]) > 0.0 and not one_pass
	sun.visible = not one_pass
	if sun.shadow_enabled:
		sun.directional_shadow_max_distance = float(d["shadow_m"])
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if int(d["splits"]) == 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_split_1 = 0.28
		sun.directional_shadow_fade_start = 0.75
		sun.shadow_bias = 0.05
		sun.shadow_normal_bias = 1.6
		sun.shadow_blur = 1.0
	for key: String in ["plant_bark", "plant_bark_palm", "far"]:
		if _mats.has(key):
			_mats[key].set_shader_parameter("near_r", float(d["near_r"]))
	ground_plant().set_shader_parameter("near_r", maxf(float(d["ground_r"]), 0.1))
