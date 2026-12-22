extends Node3D
# Draws the vehicles of core/traffic.gd that are near the camera. A small pool of nodes is reused every frame (no
# allocation while driving); each node holds the body mesh and the lamp mesh of core/traffic_models.gd. Vehicles
# farther than VIEW_M are not drawn at all, and at most MAX_DRAWN are, so the cost has a fixed ceiling.
# Caller: road.gd calls setup() once and update() every frame; it sets `lamps_on` from the time of day and the rain.

const Models = preload("res://core/traffic_models.gd")

const VIEW_M := 300.0
const MAX_DRAWN := 48

var traffic = null
var lamps_on := false
var drawn := 0
var pool: Array = []                 # {"root": Node3D, "body": MeshInstance3D, "lamps": MeshInstance3D, "key": String}

func setup(t) -> void:
	traffic = t
	Models.warm()

func _slot(i: int) -> Dictionary:
	while pool.size() <= i:
		var root := Node3D.new()
		var body := MeshInstance3D.new()
		var lamps := MeshInstance3D.new()
		for m in [body, lamps]:
			var mi: MeshInstance3D = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if mi == body else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
		add_child(root)
		root.visible = false
		pool.append({"root": root, "body": body, "lamps": lamps, "key": ""})
	return pool[i]

# Places the pool on the vehicles within VIEW_M of `centre` (a plan position).
func update(centre: Vector2) -> void:
	if traffic == null:
		return
	var list: Array = traffic.near(centre, VIEW_M)
	if list.size() > MAX_DRAWN:                           # when there are more than the pool holds, the nearest ones are drawn
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["at"] as Vector2).distance_squared_to(centre) < (b["at"] as Vector2).distance_squared_to(centre))
	var n := mini(list.size(), MAX_DRAWN)
	for i in n:
		var v: Dictionary = list[i]
		var s := _slot(i)
		var ps: Dictionary = traffic.pose(v)
		var key := "%s|%d" % [v["kind"], int(v["variant"]) % 6]
		var root: Node3D = s["root"]
		if s["key"] != key:
			var m := Models.build(String(v["kind"]), int(v["variant"]))
			(s["body"] as MeshInstance3D).mesh = m["body"]
			(s["lamps"] as MeshInstance3D).mesh = m["lamps"]
			s["key"] = key
		(s["lamps"] as MeshInstance3D).visible = lamps_on
		var p: Vector3 = ps["p"]
		root.position = p
		root.rotation = Vector3(float(ps["pitch"]), float(ps["yaw"]), 0.0)
		root.visible = true
	for i in range(n, pool.size()):
		(pool[i]["root"] as Node3D).visible = false
	drawn = n
