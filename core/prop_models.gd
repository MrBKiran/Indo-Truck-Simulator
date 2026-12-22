extends RefCounted
# The practice yard's toll plaza: two booth islands under the same steel canopy as the highway plazas (core/site_models.gd).
# One mesh in the shared photo-textured material. art.gd places it and owns the collision boxes: 0.9 m x 3.5 m per island.

const MeshKit = preload("res://core/mesh_kit.gd")
const Look = preload("res://core/look.gd")
const SiteModels = preload("res://core/site_models.gd")

const ISLAND_X := [0.0, -8.2]
const GANTRY_X := -4.1                      # the middle of the lane between the islands
const YELLOW := Color("d99f1c")
const DARK := Color("26282a")

static func toll_plaza() -> ArrayMesh:
	var k := MeshKit.new()
	k.kind = MeshKit.M_CONCRETE
	k.box(Vector3(GANTRY_X, 0.005, 0.0), Vector3(13.6, 0.02, 11.0), Color("a8a59b"))
	k.kind = MeshKit.M_SIGN
	for zc: float in [13.0, 14.2, 15.4, 16.6, -13.0, -14.2, -15.4, -16.6]:
		k.box(Vector3(GANTRY_X, 0.014, zc), Vector3(7.6, 0.02, 0.32), Color("d8d6ca"))
	for x: float in ISLAND_X:
		_island(k, x)
	SiteModels.toll_canopy(k, float(ISLAND_X[1]), float(ISLAND_X[0]), [GANTRY_X])
	return k.to_mesh(Look.solid())

static func _island(k: MeshKit, x: float) -> void:
	k.kind = MeshKit.M_CONCRETE
	k.box(Vector3(x, 0.14, 0.0), Vector3(1.8, 0.28, 7.0), Color("b9b5aa"))
	k.kind = MeshKit.M_PAINT
	for s: float in [-1.0, 1.0]:
		for j in 14:
			k.box(Vector3(x + s * 0.845, 0.20, -3.25 + 0.5 * j), Vector3(0.11, 0.18, 0.5), YELLOW if j % 2 == 0 else DARK)
	for z: float in [-3.0, 3.0]:                                           # crash drums
		k.lathe(Vector3(x, 0.28, z), PackedVector2Array([Vector2(0.44, 0.0), Vector2(0.44, 0.34), Vector2(0.46, 0.36), Vector2(0.44, 0.38), Vector2(0.42, 0.68), Vector2(0.44, 0.70), Vector2(0.42, 0.72), Vector2(0.40, 1.0), Vector2(0.0, 1.03)]), 16, YELLOW, 1)
		k.cylinder(Vector3(x, 0.80, z), 0.452, 0.16, 16, DARK, 1, false)
	# the booth stands behind the canopy column: plaster below, glass all round, a sheet roof with an air cooler
	for z: float in [1.45]:
		k.kind = MeshKit.M_PLASTER
		k.box(Vector3(x, 0.88, z), Vector3(1.3, 1.20, 1.9), Color("d8cfb8"))
		k.kind = MeshKit.M_PAINT
		k.box(Vector3(x, 0.50, z), Vector3(1.33, 0.44, 1.93), Color("1f4a86"))
		k.kind = MeshKit.M_GLASS
		k.box(Vector3(x, 2.02, z), Vector3(1.24, 1.10, 1.84), Color("2a3a40"))
		k.kind = MeshKit.M_STEEL
		for a: float in [-1.0, 1.0]:
			for b: float in [-1.0, 0.0, 1.0]:
				k.box(Vector3(x + a * 0.63, 2.02, z + b * 0.92), Vector3(0.07, 1.12, 0.07), Color("c3c7c8"))
			k.box(Vector3(x + a * 0.70, 1.48, z), Vector3(0.20, 0.05, 1.7), Color("c3c7c8"))
		k.kind = MeshKit.M_SHEET
		k.bevel_box(Vector3(x, 2.66, z), Vector3(1.70, 0.16, 2.3), 0.04, Color("1f4a86"))
		k.kind = MeshKit.M_STEEL
		k.bevel_box(Vector3(x + 0.15, 2.95, z + 0.3), Vector3(0.75, 0.42, 0.55), 0.04, Color("b9bdbd"))
	k.kind = MeshKit.M_STEEL                                               # the barrier post on the lane side
	k.bevel_box(Vector3(x, 0.78, -1.9), Vector3(0.34, 1.0, 0.34), 0.05, Color("a3271f"))
