extends RefCounted
# Puts the Phase 3 sites into the streamed road scene: the two depot warehouses, the fuel station, a toll gantry over
# each gate, and painted bay outlines with their letters. Positions come from core/road_run.gd (which reads
# data/road_job.json), so the pictures and the rules always agree. Everything is built when the cell that contains
# it is streamed in and freed with that cell, so nothing here stays in memory for the whole map.
#
# Callers: road.gd creates one, passes it to the stream (`stream.sites`), and the stream calls populate() for every
# cell it builds and keeps_out() while it places trees and poles, so no tree grows through a building or a gantry.

const SiteModels = preload("res://core/site_models.gd")
const Collision = preload("res://core/collision.gd")
const Money = preload("res://core/money.gd")
const DepotModels = preload("res://core/depot_models.gd")

const GANTRY_X_LEFT := -8.2           # local x of the pillars: the verge on the left of travel ...
const GANTRY_X_RIGHT := 7.6           # ... and the median on the right
const LANE_X := [-3.5, 0.0, 3.5]      # one signal and one reader per lane (matches data/traffic.json lane offsets)

var map = null
var run = null
var items: Array = []                 # {"id", "kind", "pos": Vector3, "yaw", "cell", "boxes", "model", "paint"}
var keep: Array = []                  # Vector3(x, z, radius): no trees or poles inside

func setup(run_in, map_in) -> void:
	run = run_in
	map = map_in
	items.clear()
	keep.clear()
	for id: String in run.sites:
		match String(run.sites[id]["kind"]):
			"depot":
				if run.sites[id].has("building_y") and run.cfg["depots"][id].has("bay_offset_m"):
					_yard(id)
				else:
					_building(id, "warehouse")
				_paint(id, Color("f0c020"))
			"fuel":
				_building(id, "fuel")
				_paint(id, Color("4fd0e0"))
	for g: Dictionary in run.gates:
		_gate(g)
	for it: Dictionary in items:                 # built now, so that no frame of the drive has to wait for one
		if not String(it["kind"]) in ["paint", "apron", "yard"]:
			_model(it)

# local (x right, z back) of an object that faces `face` and stands at `origin` -> world plan position
static func world_of(origin: Vector2, face: Vector2, xl: float, zl: float) -> Vector2:
	var right := Vector2(-face.y, face.x)
	return origin + right * xl + face * (-zl)

static func yaw_of(f: Vector2) -> float:
	return atan2(-f.x, -f.y)

func _building(id: String, kind: String) -> void:
	var s: Dictionary = run.sites[id]
	var bc: Vector2 = s["building_c"]
	var face: Vector2 = s["face"]
	var y := float(s["y"]) - (0.45 if kind == "warehouse" else 0.25)
	var it := {"id": id, "kind": kind, "pos": Vector3(bc.x, y, bc.y), "yaw": yaw_of(face), "boxes": [], "model": {}, "paint": null, "name": String(s.get("name", id))}
	var yl := y - 1.0
	var yh := y + 9.0
	if kind == "warehouse":
		it["boxes"].append(_obb(id + "_wall", world_of(bc, face, 0.0, 0.0), 6.1, 10.1, face, yl, yh))
		it["boxes"].append(_obb(id + "_dock", world_of(bc, face, 0.0, -7.1), 1.1, 10.0, face, yl, y + 1.4))
		it["boxes"].append(_obb(id + "_annex", world_of(bc, face, 12.0, -1.0), 2.6, 1.9, face, yl, yh))
		keep.append(Vector3(bc.x, bc.y, 17.0))
		keep.append(Vector3(world_of(bc, face, 12.0, -1.0).x, world_of(bc, face, 12.0, -1.0).y, 6.0))
	else:
		for x in [-6.0, 0.0, 6.0]:
			it["boxes"].append(_obb("%s_col%d" % [id, int(x)], world_of(bc, face, x, -2.0), 0.4, 0.4, face, yl, yh))
		it["boxes"].append(_obb(id + "_shop", world_of(bc, face, 0.0, 4.0), 2.6, 4.6, face, yl, yh))
		for x in [-3.2, 3.2]:
			it["boxes"].append(_obb("%s_isl%d" % [id, int(x)], world_of(bc, face, x, -7.6), 0.5, 1.5, face, yl, y + 2.4))
		keep.append(Vector3(bc.x, bc.y, 14.0))
	it["cell"] = map.cell_of(bc.x, bc.y)
	var bay: Dictionary = s["bay"]
	var bc2: Vector2 = bay["c"]
	keep.append(Vector3(bc2.x, bc2.y, 10.0))
	items.append(it)

# A depot of the long map: its yard and buildings by type, and the concrete between the road and the yard.
func _yard(id: String) -> void:
	var s: Dictionary = run.sites[id]
	var def: Dictionary = run.cfg["depots"][id]
	var bc: Vector2 = s["building_c"]
	var face: Vector2 = s["face"]
	var y := float(s["building_y"])
	var road_z := float(def["building_offset_m"])
	var m := DepotModels.build(String(s["type"]), Color(String(def["wall"])), Color(String(def["trim"])), road_z)
	var it := {"id": id, "kind": "yard", "pos": Vector3(bc.x, y, bc.y), "yaw": yaw_of(face), "boxes": [], "model": m, "paint": null, "name": String(s["name"]), "cell": map.cell_of(bc.x, bc.y)}
	for i in (m["boxes"] as Array).size():
		var b: Array = m["boxes"][i]
		it["boxes"].append(_obb("%s_b%d" % [id, i], world_of(bc, face, float(b[0]), float(b[1])), float(b[2]), float(b[3]), face, y - 1.5, y + float(b[4])))
	items.append(it)
	var out: Vector2 = -face
	var rc: Vector2 = s["road_c"]
	items.append({"id": "apron_" + id, "kind": "apron", "pos": Vector3.ZERO, "yaw": 0.0, "boxes": [], "model": {}, "cell": map.cell_of(rc.x + out.x * 8.0, rc.y + out.y * 8.0),
		"paint": DepotModels.apron(rc, s["axis"], out, 21.0, 3.3, 16.8, func(q: Vector2) -> float: return map.paving_h(q.x, q.y))})
	keep.append(Vector3(bc.x, bc.y, 24.0))
	for a: float in [-14.0, 0.0, 14.0]:
		var q: Vector2 = rc + (s["axis"] as Vector2) * a + out * 9.0
		keep.append(Vector3(q.x, q.y, 11.0))

func _obb(id: String, c: Vector2, hx: float, hz: float, face: Vector2, y0: float, y1: float) -> Dictionary:
	return {"id": "site_" + id, "cx": c.x, "cz": c.y, "hx": hx, "hz": hz, "yaw": yaw_of(face), "y0": y0, "y1": y1}

func _gate(g: Dictionary) -> void:
	var o: Vector2 = g["origin"]
	var d: Vector2 = g["dir"]
	var y := float(g["y"]) - 0.4
	var it := {"id": "gate_" + String(g["id"]), "kind": "gantry", "pos": Vector3(o.x, y, o.y), "yaw": yaw_of(d), "boxes": [], "model": {}, "paint": null,
		"plaza": String(g["plaza"]), "fee_paise": int(g["fee_paise"])}
	for x in [GANTRY_X_LEFT, GANTRY_X_RIGHT]:
		it["boxes"].append(_obb("%s_pillar%d" % [String(g["id"]), int(x * 10.0)], world_of(o, d, x, 0.0), 0.42, 0.42, d, y - 1.0, y + 9.0))
	it["cell"] = map.cell_of(o.x, o.y)
	keep.append(Vector3(o.x, o.y, 11.0))
	items.append(it)

# The painted outline and letters of a depot or fuel bay.
func _paint(id: String, col: Color) -> void:
	var s: Dictionary = run.sites[id]
	var bay: Dictionary = s["bay"]
	var c: Vector2 = bay["c"]
	var f: Vector2 = bay["f"]
	var hl := float(bay["hl"])
	var hw := float(bay["hw"])
	var left := Vector2(f.y, -f.x)
	var pts: Array = []
	for corner in [[1.0, 1.0], [1.0, -1.0], [-1.0, -1.0], [-1.0, 1.0]]:
		var q: Vector2 = c + f * (float(corner[0]) * hl) + left * (float(corner[1]) * hw)
		var sf: Dictionary = map.surface(q.x, q.y, float(s["y"]), -1)
		pts.append(Vector3(q.x, map.paving_h(q.x, q.y) + 0.10 if map.on_apron(q) else float(sf["y"]) + 0.05, q.y))
	var it := {"id": "paint_" + id, "kind": "paint", "pos": Vector3(c.x, float(s["y"]), c.y), "yaw": yaw_of(f), "boxes": [], "model": {},
		"paint": SiteModels.bay_outline(pts, col), "letter": "FUEL" if String(s["kind"]) == "fuel" else id, "hl": hl, "letter_col": col}
	it["cell"] = map.cell_of(c.x, c.y)
	items.append(it)

# True when a tree or pole at this plan position would stand in a site.
func keeps_out(x: float, z: float) -> bool:
	for k: Vector3 in keep:
		var dx := x - k.x
		var dz := z - k.y
		if dx * dx + dz * dz < k.z * k.z:
			return true
	return false

func _label(l: Dictionary, text_override: String) -> Label3D:
	var n := Label3D.new()
	n.text = text_override if text_override != "" else String(l["text"])
	n.font_size = 64
	n.pixel_size = 0.014 * float(l["size"])
	n.modulate = l["col"]
	n.outline_size = 10
	n.outline_modulate = Color(0.04, 0.07, 0.1, 0.9)
	n.double_sided = false
	n.shaded = false
	n.position = l["pos"]
	if String(l.get("tag", "")) != "back":
		n.rotation.y = PI                                       # the model's front looks towards -z; Label3D faces +z
	return n

# Adds every site that lives in cell `k` under `root`; registers its collision boxes and returns their ids.
func populate(root: Node3D, k: Vector2i, world: Collision) -> Array:
	var ids: Array = []
	for it: Dictionary in items:
		if it["cell"] != k:
			continue
		var holder := Node3D.new()
		holder.name = String(it["id"])
		root.add_child(holder)
		match String(it["kind"]):
			"warehouse", "fuel", "gantry", "yard":
				var m := _model(it)
				var mi := MeshInstance3D.new()
				mi.mesh = m["mesh"]
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				holder.add_child(mi)
				if m.has("extra"):
					var mx := MeshInstance3D.new()
					mx.mesh = m["extra"]
					holder.add_child(mx)
				holder.position = it["pos"]
				holder.rotation = Vector3(0.0, float(it["yaw"]), 0.0)
				for l: Dictionary in m["labels"]:
					var text := ""
					if String(l.get("tag", "")) == "name":
						text = String(it["name"])
					holder.add_child(_label(l, text))
			"apron":
				var ma := MeshInstance3D.new()
				ma.mesh = it["paint"]
				ma.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(ma)
			"paint":
				var mi := MeshInstance3D.new()
				mi.mesh = it["paint"]
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(mi)
				for end in [-1.0, 1.0]:                                            # a big letter at each end, readable on approach from either side
					var n := Label3D.new()
					n.text = String(it["letter"])
					n.font_size = 64
					n.pixel_size = 0.02 if String(it["letter"]).length() == 1 else 0.012
					n.modulate = it["letter_col"]
					n.outline_size = 6
					n.shaded = false
					n.double_sided = false
					var e: float = end
					var local_z := e * (float(it["hl"]) - 2.2)
					var pos: Vector3 = it["pos"]
					var fwd := Vector2(-sin(float(it["yaw"])), -cos(float(it["yaw"])))
					n.position = Vector3(pos.x + fwd.x * -local_z, pos.y + 0.12, pos.z + fwd.y * -local_z)
					n.rotation = Vector3(-PI * 0.5, float(it["yaw"]) + (PI if e > 0.0 else 0.0), 0.0)
					holder.add_child(n)
		for b: Dictionary in it["boxes"]:
			world.add_obb(String(b["id"]), float(b["cx"]), float(b["cz"]), float(b["hx"]), float(b["hz"]), float(b["yaw"]), float(b["y0"]), float(b["y1"]))
			ids.append(String(b["id"]))
	return ids

func _model(it: Dictionary) -> Dictionary:
	if not (it["model"] as Dictionary).is_empty():
		return it["model"]
	var m: Dictionary
	match String(it["kind"]):
		"warehouse":
			m = SiteModels.warehouse(Color("1d6b7a") if String(it["id"]) == "A" else Color("8a3b2f"), Color("e6dfca"))
		"fuel":
			m = SiteModels.fuel_station("%s / L" % Money.to_text(int(run.sites[String(it["id"])].get("price", run.cfg.get("fuel", {}).get("price_paise_per_l", 0)))))
		_:
			m = SiteModels.toll_gantry(GANTRY_X_LEFT, GANTRY_X_RIGHT, LANE_X, "FASTag  %s" % Money.to_text(int(it["fee_paise"])), String(it["plaza"]))
	it["model"] = m
	return m
