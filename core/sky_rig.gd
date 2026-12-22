extends RefCounted
# Applies the time of day (core/day_night.gd), the weather (core/weather.gd) and the region's air (core/look.gd) to a scene:
# a photographed sky that gives both the picture and the ambient light, the sun's direction, colour and shadows, haze that
# closes in as visibility drops, the hills, light rain around the camera, and the truck's two headlights. It holds no game
# state, only scene nodes. Changing the sky makes the engine recompute its ambient light, which is slow on an HD 520, so
# the sky is only touched when the sun or the clouds have moved a visible step.
# Callers: road.gd (_environment, refresh) and art.gd (the yard, at a fixed time).

const DayNight = preload("res://core/day_night.gd")
const Horizon = preload("res://core/horizon.gd")
const Look = preload("res://core/look.gd")

const HAZE_DAY := Color("c9dde0")          # DayNight's daytime fog colour; the region's haze takes its place
const RAIN_AMOUNT := 500
# Where the sun (or moon) stands in each photo, as a fraction of the full circle, and how bright the photo is shown.
const PHOTOS := {
	"clear": {"file": "sky_clear", "u": 0.5947, "gain": 1.0},
	"overcast": {"file": "sky_overcast", "u": 0.582, "gain": 0.9},
	"dusk": {"file": "sky_dusk", "u": 0.5996, "gain": 0.95},
	"night": {"file": "sky_night", "u": 0.1426, "gain": 0.40, "tint": Vector3(0.42, 0.60, 1.10)},
}

var sun: DirectionalLight3D
var env: Environment
var sky: ShaderMaterial
var horizon := {}
var rain: CPUParticles3D
var rain_mat: StandardMaterial3D
var lamp_rig: Node3D
var spots: Array = []
var last := {}
var lamps_on := false
var sky_key := ""                          # the quantised state the sky was last set for
var sky_updates := 0
var amb := Vector3(0.36, 0.42, 0.58)       # light from the whole sky onto level ground

# The light each sky gives level ground (linear). Under cloud the sun is weak and the sky does most of the work.
const SKY_LIGHT := {"clear": Vector3(0.29, 0.35, 0.47), "overcast": Vector3(0.50, 0.53, 0.58), "dusk": Vector3(0.21, 0.17, 0.20), "night": Vector3(0.020, 0.027, 0.048)}

# The sun, the environment and the sky for a scene. Returns [DirectionalLight3D, Environment, ShaderMaterial].
static func make_scene_light(parent: Node3D) -> Array:
	var light := DirectionalLight3D.new()
	parent.add_child(light)
	light.rotation_degrees = Vector3(-52, -38, 0)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/sky.gdshader")
	var s := Sky.new()
	s.sky_material = mat
	s.radiance_size = Sky.RADIANCE_SIZE_64
	s.process_mode = Sky.PROCESS_MODE_QUALITY
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = s
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR   # only for signs and small parts; see shaders/sun.gdshaderinc
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR             # the shaders roll bright colours off themselves
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_sky_affect = 0.0
	e.fog_depth_curve = 1.5
	var we := WorldEnvironment.new()
	we.environment = e
	parent.add_child(we)
	return [light, e, mat]

func setup(parent: Node3D, sun_in: DirectionalLight3D, env_in: Environment, sky_in: ShaderMaterial, horizon_in: Dictionary) -> void:
	sun = sun_in
	env = env_in
	sky = sky_in
	horizon = horizon_in
	rain = CPUParticles3D.new()
	rain.amount = RAIN_AMOUNT
	rain.lifetime = 0.55
	rain.local_coords = true
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(15.0, 0.2, 15.0)
	rain.direction = Vector3(0.0, -1.0, 0.0)
	rain.spread = 2.0
	rain.gravity = Vector3.ZERO
	rain.initial_velocity_min = 22.0
	rain.initial_velocity_max = 27.0
	var quad := QuadMesh.new()
	quad.size = Vector2(0.018, 0.55)
	rain_mat = StandardMaterial3D.new()
	rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	rain_mat.albedo_color = Color(0.78, 0.84, 0.92, 0.0)
	rain_mat.disable_receive_shadows = true
	quad.material = rain_mat
	rain.mesh = quad
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.emitting = false
	rain.visible = false
	parent.add_child(rain)
	lamp_rig = Node3D.new()
	parent.add_child(lamp_rig)
	for x: float in [-0.85, 0.85]:
		var s := SpotLight3D.new()
		s.position = Vector3(x, 1.9, -4.9)                          # a little above the real lamps, so the road does not go black
		s.rotation_degrees = Vector3(-6.0, signf(-x) * 2.0, 0.0)
		s.spot_range = 80.0
		s.spot_angle = 30.0
		s.spot_attenuation = 1.0
		s.light_energy = 26.0
		s.light_color = Color("fff0cf")
		s.shadow_enabled = false
		s.visible = false
		lamp_rig.add_child(s)
		spots.append(s)

static func _v(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b)

# Which photos make the sky at this sun elevation and cloud cover: [name, weight] pairs, strongest first.
static func sky_mix(el: float, cloud: float) -> Array:
	var day := smoothstep(5.0, 15.0, el)
	var night := 1.0 - smoothstep(-9.0, -3.0, el)
	var dusk := maxf(1.0 - day - night, 0.0)
	var grey := smoothstep(0.40, 0.80, cloud)
	var w := [["clear", day * (1.0 - grey)], ["dusk", dusk * (1.0 - 0.75 * grey)], ["night", night], ["overcast", (day + dusk * 0.75) * grey]]
	w.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
	return w

func _set_sky(dn: Dictionary, cloud: float, haze: Color) -> void:
	var el := float(dn["el"])
	var key := "%d|%d|%s" % [roundi(el * (2.0 if el < 18.0 else 0.4)), roundi(cloud * 12.0), Look.region_id]
	if key == sky_key:
		return
	sky_key = key
	sky_updates += 1
	var to_sun: Vector3 = -(dn["light_dir"] as Vector3)
	var at := atan2(to_sun.x, -to_sun.z) / TAU + 0.5
	var blend := sky_mix(el, cloud)
	var total := float(blend[0][1]) + float(blend[1][1])
	var dim := lerpf(0.35, 1.0, smoothstep(-4.0, 10.0, el))
	for i in 2:
		var name := String(blend[i][0])
		var p: Dictionary = PHOTOS[name]
		var g := float(p["gain"]) * (dim if name == "overcast" else 1.0)
		var s: String = ["a", "b"][i]
		sky.set_shader_parameter("photo_" + s, Look.tex(String(p["file"])))
		sky.set_shader_parameter("turn_" + s, float(p["u"]) - at)
		sky.set_shader_parameter("gain_" + s, Vector3(p.get("tint", Vector3.ONE)) * g)
	amb = Vector3.ZERO
	for b: Array in blend:
		amb += SKY_LIGHT[b[0]] * float(b[1]) * (dim if String(b[0]) == "overcast" else 1.0)
	var glass := Look.solid()                       # what windows, paint and chrome mirror
	glass.set_shader_parameter("sky_photo", Look.tex(String(PHOTOS[blend[0][0]]["file"])))
	glass.set_shader_parameter("sky_turn", float(PHOTOS[blend[0][0]]["u"]) - at)
	glass.set_shader_parameter("sky_gain", float(PHOTOS[blend[0][0]]["gain"]))
	sky.set_shader_parameter("blend", float(blend[1][1]) / maxf(total, 0.001))
	sky.set_shader_parameter("haze", _v(haze))
	sky.set_shader_parameter("haze_top", lerpf(0.13, 0.30, cloud))

# The share of light that comes back up from the soil.
static func _soil() -> Vector3:
	var c := Look.lin(String(Look.region()["soil"][1]))
	var grey := (c.x + c.y + c.z) / 3.0
	return c.lerp(Vector3(grey, grey, grey), 0.55)      # most of what lights a wall or a car from below is road and concrete

# Sets everything for business time `minutes` and the weather dictionary `wx` (from Weather.at). Returns the sky record.
func apply(minutes: float, start_doy: int, wx: Dictionary, cam_pos: Vector3) -> Dictionary:
	var cloud := float(wx.get("cloud", 0.0))
	var dn := DayNight.at(minutes, start_doy, cloud)
	last = dn
	var region := Look.region()
	var fog: Color = dn["fog_color"]
	var air := Color(clampf(fog.r / HAZE_DAY.r, 0.0, 1.0), clampf(fog.g / HAZE_DAY.g, 0.0, 1.0), clampf(fog.b / HAZE_DAY.b, 0.0, 1.0))
	var haze := Color(String(region["haze"])) * air
	var mist := clampf(float(wx.get("mist", 0.0)) * 1.5, 0.0, 0.85)     # mist is water, not dust: it takes the sunrise colour only weakly
	if mist > 0.0:
		var grey := 0.35 * haze.r + 0.4 * haze.g + 0.25 * haze.b
		haze = haze.lerp(Color(grey * 0.98, grey * 1.02, grey * 1.07) * 1.12, mist)
	_set_sky(dn, cloud, haze)
	sun.light_color = dn["light_color"]
	sun.light_energy = float(dn["light_energy"]) * 1.9
	sun.basis = Basis.looking_at(dn["light_dir"], Vector3.UP)
	env.fog_light_color = haze
	var vis := float(wx.get("visibility_m", 520.0)) * float(region["haze_m"]) / 520.0
	env.fog_depth_end = minf(vis, 552.0)
	env.fog_depth_begin = vis * 0.12
	var sunny := sun.light_energy * maxf(-(dn["light_dir"] as Vector3).y, 0.0)
	env.ambient_light_color = Color(amb.x, amb.y, amb.z).linear_to_srgb()
	env.ambient_light_energy = 1.0
	RenderingServer.global_shader_parameter_set("amb_up", amb)
	RenderingServer.global_shader_parameter_set("amb_down", _soil() * (amb + _v(sun.light_color) * sunny * 0.6))
	RenderingServer.global_shader_parameter_set("haze_rgb", _v(haze))
	RenderingServer.global_shader_parameter_set("sun_to", -(dn["light_dir"] as Vector3))
	RenderingServer.global_shader_parameter_set("sun_rgb", _v(sun.light_color) * sun.light_energy)
	RenderingServer.global_shader_parameter_set("haze_d", Vector4(env.fog_depth_begin, env.fog_depth_end, env.fog_depth_curve, 1.0 if sun.shadow_enabled else 0.0))
	if not horizon.is_empty():
		Horizon.set_tint(horizon, air, clampf((520.0 - float(wx.get("visibility_m", 520.0))) / 300.0, 0.0, 1.0))
	Look.set_air(float(wx.get("wetness", 0.0)), float(dn["night"]))
	var r := float(wx.get("rain", 0.0))
	rain.visible = r > 0.03
	rain.emitting = r > 0.03
	rain_mat.albedo_color.a = clampf(0.14 + 0.4 * r, 0.0, 0.55)
	rain.global_position = cam_pos + Vector3(0.0, 8.0, 0.0)
	lamps_on = bool(dn["lamps"]) or r > 0.45 or (cloud > 0.8 and float(dn["night"]) > 0.15)
	for s: SpotLight3D in spots:
		s.visible = lamps_on and not Look.one_pass
	return dn

# The headlights ride on the truck's pose (they stay lit in the driver's seat, where the truck model is hidden).
func follow(pos: Vector3, yaw: float, pitch: float) -> void:
	lamp_rig.position = pos
	lamp_rig.rotation = Vector3(pitch, yaw, 0.0)
	if Look.one_pass:
		var at := lamp_rig.transform * Vector3(0.0, 1.9, -4.9)
		RenderingServer.global_shader_parameter_set("lamp_at", Vector4(at.x, at.y, at.z, 1.0 if lamps_on else 0.0))
		RenderingServer.global_shader_parameter_set("lamp_to", lamp_rig.basis * Vector3(0.0, -0.1045, -0.9945))
