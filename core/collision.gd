extends RefCounted
# Plan-view (x, z) contact between one oriented box (the truck body) and static boxes (kerbs, walls, pillars, cones,
# road barriers). Separating-axis test on six axes after a uniform-grid broad phase, so the cost of a query depends on
# how many boxes are near the truck, not on how many are loaded.

const GRID_M := 24.0

var boxes: Array = []       # {"id", "cx", "cz", "hx", "hz", "soft", "ux", "uz", "y0", "y1", "r"}
var _index := {}            # id -> box
var _grid := {}             # Vector2i -> Array of boxes whose bounding circle touches that grid cell
var _grid_n := 0            # number of boxes the grid was built for; if `boxes` was set from outside, it is rebuilt
var _stamp := 0
var _qk := ""               # per-instance key for the "seen in this query" mark (box dictionaries can be shared by copies)

func _init() -> void:
	_qk = "q%d" % get_instance_id()

func _register(b: Dictionary) -> void:
	var r := sqrt(float(b["hx"]) * float(b["hx"]) + float(b["hz"]) * float(b["hz"]))
	b["r"] = r
	var c0 := _cell(float(b["cx"]) - r, float(b["cz"]) - r)
	var c1 := _cell(float(b["cx"]) + r, float(b["cz"]) + r)
	for gx in range(c0.x, c1.x + 1):
		for gz in range(c0.y, c1.y + 1):
			var k := Vector2i(gx, gz)
			var arr: Array = _grid.get(k, [])
			arr.append(b)
			_grid[k] = arr

func _unregister(b: Dictionary) -> void:
	var r := float(b["r"])
	var c0 := _cell(float(b["cx"]) - r, float(b["cz"]) - r)
	var c1 := _cell(float(b["cx"]) + r, float(b["cz"]) + r)
	for gx in range(c0.x, c1.x + 1):
		for gz in range(c0.y, c1.y + 1):
			var k := Vector2i(gx, gz)
			var arr: Array = _grid.get(k, [])
			arr.erase(b)
			if arr.is_empty():
				_grid.erase(k)

static func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / GRID_M), floori(z / GRID_M))

func _rebuild() -> void:
	_grid.clear()
	for b in boxes:
		_register(b)
	_grid_n = boxes.size()

func _push(b: Dictionary) -> void:
	var in_sync := _grid_n == boxes.size()
	boxes.append(b)
	_index[b["id"]] = b
	if in_sync:
		_register(b)
		_grid_n = boxes.size()

func add_box(id: String, cx: float, cz: float, hx: float, hz: float, soft: bool = false) -> void:
	if _index.has(id):
		remove_box(id)
	_push({"id": id, "cx": cx, "cz": cz, "hx": hx, "hz": hz, "soft": soft, "ux": Vector2(1, 0), "uz": Vector2(0, 1), "y0": -INF, "y1": INF, "r": 0.0})

# Oriented box (road barriers, parapets, buildings). hx runs along `yaw` (same convention as a vehicle: forward is
# (-sin, -cos)), hz across. y0..y1 is the height band the box occupies, so a bridge parapet does not stop traffic
# on the road underneath: query() takes the vehicle's height and ignores boxes outside its band.
func add_obb(id: String, cx: float, cz: float, hx: float, hz: float, yaw: float, y0: float = -INF, y1: float = INF) -> void:
	if _index.has(id):
		remove_box(id)
	var f := Vector2(-sin(yaw), -cos(yaw))
	_push({"id": id, "cx": cx, "cz": cz, "hx": hx, "hz": hz, "soft": false, "ux": f, "uz": Vector2(-f.y, f.x), "y0": y0, "y1": y1, "r": 0.0})

# Moves an oriented box that was added with add_obb (traffic). Cheaper than remove and add: no search of the list.
func move_obb(id: String, cx: float, cz: float, yaw: float, y0: float = -INF, y1: float = INF) -> void:
	if not _index.has(id):
		return
	var b: Dictionary = _index[id]
	var in_sync := _grid_n == boxes.size()
	if in_sync:
		_unregister(b)
	var f := Vector2(-sin(yaw), -cos(yaw))
	b["cx"] = cx
	b["cz"] = cz
	b["ux"] = f
	b["uz"] = Vector2(-f.y, f.x)
	b["y0"] = y0
	b["y1"] = y1
	if in_sync:
		_register(b)

func remove_box(id: String) -> bool:
	if not _index.has(id):
		return false
	var b: Dictionary = _index[id]
	_index.erase(id)
	var in_sync := _grid_n == boxes.size()
	if in_sync:
		_unregister(b)
	for i in boxes.size():
		if is_same(boxes[i], b):
			boxes.remove_at(i)
			break
	if in_sync:
		_grid_n = boxes.size()
	return true

func has_box(id: String) -> bool:
	return _index.has(id)

func clear() -> void:
	boxes.clear()
	_index.clear()
	_grid.clear()
	_grid_n = 0

# Forward and right unit vectors of a body with this yaw, in (x, z).
static func axes(yaw: float) -> Array:
	return [Vector2(-sin(yaw), -cos(yaw)), Vector2(cos(yaw), -sin(yaw))]

# Returns the deepest overlapping box as {"id", "soft", "depth", "normal"} or {} when free.
# `normal` points from the box towards the truck. half_w is across, half_l is along the body.
func query(center: Vector2, yaw: float, half_w: float, half_l: float, y: float = NAN) -> Dictionary:
	if _grid_n != boxes.size():
		_rebuild()
	var ax := axes(yaw)
	var f: Vector2 = ax[0]
	var r: Vector2 = ax[1]
	var body_radius := sqrt(half_w * half_w + half_l * half_l)
	var best := {}
	var best_depth := 0.0
	var c0 := _cell(center.x - body_radius, center.y - body_radius)
	var c1 := _cell(center.x + body_radius, center.y + body_radius)
	_stamp += 1
	for gx in range(c0.x, c1.x + 1):
		for gz in range(c0.y, c1.y + 1):
			var list: Array = _grid.get(Vector2i(gx, gz), [])
			for b: Dictionary in list:
				if b.get(_qk, 0) == _stamp:
					continue                                # already looked at through another grid cell
				b[_qk] = _stamp
				var d := Vector2(b["cx"], b["cz"]) - center
				var reach := body_radius + float(b["r"])
				if d.length_squared() > reach * reach:
					continue
				if not is_nan(y) and (float(b["y1"]) < y - 0.6 or float(b["y0"]) > y + 3.6):
					continue                               # the box is on another level (an overpass deck, say)
				var depth := INF
				var normal := Vector2.ZERO
				var separated := false
				var bu: Vector2 = b["ux"]
				var bv: Vector2 = b["uz"]
				for a in [Vector2(1, 0), Vector2(0, 1), f, r, bu, bv]:
					var ro: float = half_w * absf(a.dot(r)) + half_l * absf(a.dot(f))
					var rb: float = float(b["hx"]) * absf(a.dot(bu)) + float(b["hz"]) * absf(a.dot(bv))
					var overlap: float = ro + rb - absf(d.dot(a))
					if overlap <= 0.0001:
						separated = true
						break
					if overlap < depth:
						depth = overlap
						normal = -a if d.dot(a) > 0.0 else a
				if separated:
					continue
				if best.is_empty() or depth > best_depth:
					best = {"id": b["id"], "soft": b["soft"], "depth": depth, "normal": normal}
					best_depth = depth
	return best

# True when the whole body lies inside the oriented-or-axis-aligned bay rectangle.
static func body_inside_rect(center: Vector2, yaw: float, half_w: float, half_l: float, rect_center: Vector2, rect_half: Vector2) -> bool:
	var ax := axes(yaw)
	var f: Vector2 = ax[0]
	var r: Vector2 = ax[1]
	for sx in [-1.0, 1.0]:
		for sl in [-1.0, 1.0]:
			var corner: Vector2 = center + r * (half_w * sx) + f * (half_l * sl)
			if absf(corner.x - rect_center.x) > rect_half.x or absf(corner.y - rect_center.y) > rect_half.y:
				return false
	return true
