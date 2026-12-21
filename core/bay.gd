extends RefCounted
# Oriented bay rectangles on the road: the two depots, the fuel bay and the dhaba stalls. A bay is a Dictionary
# {"c": centre (x, z), "f": unit axis along the long side, "hl": half length, "hw": half width}. The truck is
# "in" a bay when all four corners of its body are inside and its heading is within a tolerance of the bay axis
# (either way round, because a depot bay is used from both directions). Plan view only, like core/collision.gd.

static func make(c: Vector2, axis: Vector2, hl: float, hw: float) -> Dictionary:
	return {"c": c, "f": axis.normalized(), "hl": hl, "hw": hw}

# Four corner points [[x, z], ...] in order round the rectangle. The longer side is the bay axis.
static func from_poly(poly: Array) -> Dictionary:
	var p: Array[Vector2] = []
	for q in poly:
		p.append(Vector2(float(q[0]), float(q[1])))
	var c := (p[0] + p[1] + p[2] + p[3]) * 0.25
	var e1 := p[1] - p[0]
	var e2 := p[2] - p[1]
	if e1.length() >= e2.length():
		return make(c, e1, e1.length() * 0.5, e2.length() * 0.5)
	return make(c, e2, e2.length() * 0.5, e1.length() * 0.5)

static func right_of(axis: Vector2) -> Vector2:
	return Vector2(-axis.y, axis.x)

# 0 when the truck is parallel to the bay axis in either direction, 90 when it is square across it.
static func heading_error_deg(yaw: float, axis: Vector2) -> float:
	var f := Vector2(-sin(yaw), -cos(yaw))
	return rad_to_deg(acos(clampf(absf(f.dot(axis.normalized())), 0.0, 1.0)))

# `slack` makes the bay that much bigger on every side, for lenient bays.
static func body_inside(bay: Dictionary, center: Vector2, yaw: float, half_w: float, half_l: float, slack := 0.0) -> bool:
	var axis: Vector2 = bay["f"]
	var r := right_of(axis)
	var f := Vector2(-sin(yaw), -cos(yaw))
	var tr := Vector2(cos(yaw), -sin(yaw))
	for sx in [-1.0, 1.0]:
		for sl in [-1.0, 1.0]:
			var corner: Vector2 = center + tr * (half_w * sx) + f * (half_l * sl) - (bay["c"] as Vector2)
			if absf(corner.dot(axis)) > float(bay["hl"]) + slack or absf(corner.dot(r)) > float(bay["hw"]) + slack:
				return false
	return true

static func contains(bay: Dictionary, center: Vector2, yaw: float, half_w: float, half_l: float, tol_deg: float, slack := 0.0) -> bool:
	return heading_error_deg(yaw, bay["f"]) <= tol_deg and body_inside(bay, center, yaw, half_w, half_l, slack)

static func corners(bay: Dictionary) -> Array[Vector2]:
	var axis: Vector2 = bay["f"]
	var r := right_of(axis)
	var c: Vector2 = bay["c"]
	var a: float = bay["hl"]
	var w: float = bay["hw"]
	return [c - axis * a - r * w, c + axis * a - r * w, c + axis * a + r * w, c - axis * a + r * w]
