extends Node3D
# The detailed trees, bushes and grass around the camera. Each species is one MultiMesh for the whole game; when the camera
# has moved a few metres its rows are copied together again from the loaded cells (core/plants.gd made them on a worker
# thread). Beyond Look's near_r the per-cell pictures of core/road_stream.gd take over.

const Plants = preload("res://core/plants.gd")
const Look = preload("res://core/look.gd")

const STEP_M := 9.0                        # refill after this much travel

var cells := {}                            # Vector2i -> {"trees", "ground"} from Plants.scatter
var nodes := {}                            # species -> MultiMeshInstance3D
var centre := Vector2(INF, INF)
var dirty := true
var counts := {}

func put(k: Vector2i, plants: Dictionary) -> void:
	cells[k] = plants
	dirty = true

func drop(k: Vector2i) -> void:
	cells.erase(k)

func clear() -> void:
	cells.clear()
	dirty = true

func update(at: Vector2) -> void:
	Look.set_eye(at)
	if not dirty and at.distance_squared_to(centre) < STEP_M * STEP_M:
		return
	dirty = false
	centre = at
	var q := Look.q()
	for s: String in Plants.TREES:
		_fill(s, "trees", Plants.TREE_BUCKET, float(q["near_r"]) + STEP_M)
	for s: String in Plants.GROUND:
		_fill(s, "ground", Plants.GROUND_BUCKET, float(q["ground_r"]) + STEP_M if float(q["ground_r"]) > 0.0 else 0.0)

func _fill(species: String, layer: String, bucket: float, radius: float) -> void:
	var rows := PackedFloat32Array()
	if radius > 0.0:
		var b0 := Vector2i(floori((centre.x - radius) / bucket), floori((centre.y - radius) / bucket))
		var b1 := Vector2i(floori((centre.x + radius) / bucket), floori((centre.y + radius) / bucket))
		for k: Vector2i in cells:
			var all: Dictionary = cells[k][layer]
			if not all.has(species):
				continue
			var d: Dictionary = all[species]
			for bz in range(b0.y, b1.y + 1):
				for bx in range(b0.x, b1.x + 1):
					var key := Vector2i(bx, bz)
					if not d.has(key):
						continue
					var nx := clampf(centre.x, bx * bucket, (bx + 1) * bucket)
					var nz := clampf(centre.y, bz * bucket, (bz + 1) * bucket)
					if Vector2(nx, nz).distance_squared_to(centre) < radius * radius:
						rows.append_array(d[key])
	counts[species] = rows.size() / 16
	var node: MultiMeshInstance3D = nodes.get(species)
	if node == null:
		if rows.is_empty():
			return
		node = MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Plants.mesh(species)
		node.multimesh = mm
		node.material_override = Look.ground_plant() if layer == "ground" else Look.plant(Plants.bark_of(species))
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if layer == "ground" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(node)
		nodes[species] = node
	node.visible = not rows.is_empty()
	if rows.is_empty():
		return
	node.multimesh.instance_count = rows.size() / 16
	node.multimesh.buffer = rows
	node.custom_aabb = AABB(Vector3(centre.x - radius - bucket, -500.0, centre.y - radius - bucket), Vector3(2.0 * (radius + bucket), 9000.0, 2.0 * (radius + bucket)))
