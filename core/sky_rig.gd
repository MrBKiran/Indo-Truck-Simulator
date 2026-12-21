extends RefCounted
# Applies the time of day (core/day_night.gd) and the weather (core/weather.gd) to the road scene: the sun's direction
# and colour, the sky gradient, ambient light, fog (which closes in as visibility drops in rain), the hills and clouds,
# a light rain of streaks around the camera, and the truck's two headlights. It holds no game state, only scene nodes.
# Rain is 500 CPU particles (a few tenths of a millisecond) and the headlights are two unshadowed spot lights, the
# only dynamic lights in the scene, which is what the Compatibility renderer on an HD 520 can afford.
# Caller: road.gd creates it in _environment() and calls apply() every frame and follow() with the truck's pose.

const DayNight = preload("res://core/day_night.gd")
const Horizon = preload("res://core/horizon.gd")

const HAZE_DAY := Color("c9dde0")
const CLOUD_DAY := Color("d6e5e3")
const RAIN_AMOUNT := 500

var sun: DirectionalLight3D
var env: Environment
var sky: ProceduralSkyMaterial
var horizon := {}
var rain: CPUParticles3D
var rain_mat: StandardMaterial3D
var lamp_rig: Node3D
var spots: Array = []
var last := {}
var lamps_on := false

func setup(parent: Node3D, sun_in: DirectionalLight3D, env_in: Environment, sky_in: ProceduralSkyMaterial, horizon_in: Dictionary) -> void:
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
	for x in [-0.85, 0.85]:
		var s := SpotLight3D.new()
		s.position = Vector3(x, 1.0, -4.9)
		s.rotation_degrees = Vector3(-3.5, 0.0, 0.0)
		s.spot_range = 70.0
		s.spot_angle = 26.0
		s.spot_attenuation = 0.8
		s.light_energy = 2.6
		s.light_color = Color("fff0cf")
		s.shadow_enabled = false
		s.visible = false
		lamp_rig.add_child(s)
		spots.append(s)

# Sets everything for business time `minutes` and the weather dictionary `wx` (from Weather.at). Returns the sky record.
func apply(minutes: float, start_doy: int, wx: Dictionary, cam_pos: Vector3) -> Dictionary:
	var cloud := float(wx.get("cloud", 0.0))
	var dn := DayNight.at(minutes, start_doy, cloud)
	last = dn
	sky.sky_top_color = dn["sky_top"]
	sky.sky_horizon_color = dn["sky_horizon"]
	sky.ground_horizon_color = dn["ground_horizon"]
	sky.ground_bottom_color = dn["ground_bottom"]
	sun.light_color = dn["light_color"]
	sun.light_energy = float(dn["light_energy"])
	sun.basis = Basis.looking_at(dn["light_dir"], Vector3.UP)
	env.ambient_light_color = dn["ambient_color"]
	env.ambient_light_energy = float(dn["ambient_energy"])
	env.fog_light_color = dn["fog_color"]
	var vis := float(wx.get("visibility_m", 520.0))
	env.fog_depth_end = vis
	env.fog_depth_begin = vis * 0.42
	var fog: Color = dn["fog_color"]
	var hills := Color(clampf(fog.r / HAZE_DAY.r, 0.0, 1.0), clampf(fog.g / HAZE_DAY.g, 0.0, 1.0), clampf(fog.b / HAZE_DAY.b, 0.0, 1.0))
	var sh: Color = dn["sky_horizon"]
	var clouds := Color(clampf(sh.r / CLOUD_DAY.r, 0.0, 1.0), clampf(sh.g / CLOUD_DAY.g, 0.0, 1.0), clampf(sh.b / CLOUD_DAY.b, 0.0, 1.0))
	Horizon.set_tint(horizon, hills, clouds)
	var r := float(wx.get("rain", 0.0))
	rain.visible = r > 0.03
	rain.emitting = r > 0.03
	rain_mat.albedo_color.a = clampf(0.14 + 0.4 * r, 0.0, 0.55)
	rain.global_position = cam_pos + Vector3(0.0, 8.0, 0.0)
	lamps_on = bool(dn["lamps"]) or r > 0.45 or (cloud > 0.8 and float(dn["night"]) > 0.15)
	for s: SpotLight3D in spots:
		s.visible = lamps_on
	return dn

# The headlights ride on the truck's pose (they stay lit in the driver's seat, where the truck model is hidden).
func follow(pos: Vector3, yaw: float, pitch: float) -> void:
	lamp_rig.position = pos
	lamp_rig.rotation = Vector3(pitch, yaw, 0.0)
