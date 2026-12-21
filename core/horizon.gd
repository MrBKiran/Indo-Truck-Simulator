extends RefCounted
# The distant backdrop of the road scene: a ring of low, hazy hills beyond the streamed terrain and a few flat
# clouds. Both follow the camera sideways (never the height of the land), so the horizon stays full without
# loading any map cells. Pure scenery: 1,000-odd triangles in two draw calls, no collision.
# Hill and cloud colours are sRGB hex; fog is switched off on both so they keep their haze colours.
# Caller: road.gd _environment() calls build(); refresh() calls follow() once a frame.

const MeshKit = preload("res://core/mesh_kit.gd")

const HILL_R := 535.0                      # inside the camera's far plane (560 m), outside the fog's end (520 m)
const SEGMENTS := 72
const HAZE := Color("c9dde0")              # the fog colour, so the base of the hills dissolves into it
const HILL_FAR := Color("97b2b8")
const HILL_TOP := Color("728f94")
const CLOUD_COUNT := 14

# The hill height at a compass angle, in metres: gentle swells plus two granite-style humps.
static func hill_height(a: float) -> float:
	var h := 16.0 + 11.0 * sin(3.0 * a + 1.0) + 7.0 * sin(7.0 * a + 2.0) + 4.0 * sin(13.0 * a)
	h += 46.0 * exp(-pow((fposmod(a + PI, TAU) - PI - 0.9) / 0.12, 2.0))
	h += 34.0 * exp(-pow((fposmod(a + PI, TAU) - PI + 2.2) / 0.16, 2.0))
	return maxf(h, 6.0)

static func build(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	var hills := MeshKit.new()
	for i in SEGMENTS:
		var a0 := TAU * i / SEGMENTS
		var a1 := TAU * (i + 1) / SEGMENTS
		var h0 := hill_height(a0)
		var h1 := hill_height(a1)
		var am := (a0 + a1) * 0.5
		var inward := Vector3(-sin(am), 0.0, cos(am))
		var b0 := Vector3(sin(a0) * HILL_R, -40.0, -cos(a0) * HILL_R)
		var b1 := Vector3(sin(a1) * HILL_R, -40.0, -cos(a1) * HILL_R)
		var m0 := Vector3(sin(a0) * HILL_R, h0 * 0.4, -cos(a0) * HILL_R)
		var m1 := Vector3(sin(a1) * HILL_R, h1 * 0.4, -cos(a1) * HILL_R)
		var t0 := Vector3(sin(a0) * HILL_R, h0, -cos(a0) * HILL_R)
		var t1 := Vector3(sin(a1) * HILL_R, h1, -cos(a1) * HILL_R)
		hills.quad(b0, b1, m1, m0, inward, HAZE.lerp(HILL_FAR, 0.5))
		hills.quad(m0, m1, t1, t0, inward, HILL_FAR.lerp(HILL_TOP, float(i % 3) * 0.25))
	var hill_mat := _flat_material()
	var cloud_mat := _flat_material()
	root.add_child(_node(hills, hill_mat))
	var clouds_root := Node3D.new()
	root.add_child(clouds_root)
	var cl := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261221
	for i in CLOUD_COUNT:
		var ang := rng.randf() * TAU
		var dist := 140.0 + rng.randf() * 340.0
		var centre := Vector3(sin(ang) * dist, 190.0 + rng.randf() * 110.0, -cos(ang) * dist)
		var size := 40.0 + rng.randf() * 60.0
		for j in 3:
			var off := Vector3((j - 1) * size * 0.7, rng.randf() * 6.0, rng.randf_range(-0.3, 0.3) * size)
			cl.blob(centre + off, Vector3(size * (0.8 + 0.3 * rng.randf()), size * 0.2, size * 0.55), 7, 3, Color("f3f7f6"), i * 3 + j, 0.1)
	cl.bake_light(Vector3(0.3, -0.9, -0.3), 0.72)
	clouds_root.add_child(_node(cl, cloud_mat))
	return {"root": root, "clouds": clouds_root, "hill_mat": hill_mat, "cloud_mat": cloud_mat}

# Tints the hills and clouds for the time of day and weather: white keeps the daytime colours, darker blues are night.
static func set_tint(h: Dictionary, hills: Color, clouds: Color) -> void:
	(h["hill_mat"] as StandardMaterial3D).albedo_color = hills
	(h["cloud_mat"] as StandardMaterial3D).albedo_color = clouds

# Keeps the backdrop centred on the camera and lets the clouds drift slowly round it.
static func follow(h: Dictionary, cam_pos: Vector3, ground_y: float, dt: float) -> void:
	var root: Node3D = h["root"]
	root.position = Vector3(cam_pos.x, ground_y, cam_pos.z)
	var clouds: Node3D = h["clouds"]
	clouds.rotation.y += dt * 0.004

static func _flat_material() -> StandardMaterial3D:
	var m := MeshKit.material(1.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	return m

static func _node(kit: MeshKit, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = kit.to_mesh(mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
