extends RefCounted
# GPS guidance on the compiled map. Given where the truck is (the map road it is on, its position and heading) and a
# goal (the graph node at the end of the road that holds the depot, plus the distance from there to the bay), it keeps
# the legal route from the current road onward and reports the next manoeuvre and the distance left. The route is
# only recomputed when the truck moves onto another road or turns round, never per frame. Pure maths, no scene nodes.
# Left and right are as seen from above with north up (x east, z south): a positive cross product is a right turn.

const RoadMap = preload("res://core/road_map.gd")

const STRAIGHT_BELOW_DEG := 25.0
const UTURN_FROM_DEG := 140.0
const ARRIVED_M := 8.0

var key := ""
var steps: Array = []
var info := {"ok": false, "text": "", "dist_m": 0.0, "to_turn_m": 0.0, "turn": "", "arrow": 0}
var reroutes := 0

static func heading(yaw: float) -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))

# Station (metres from the stored start) of the point of an edge nearest to q, and the stored-order tangent there.
static func station(map: RoadMap, ei: int, q: Vector2) -> Dictionary:
	var pts: PackedVector3Array = map.edges[ei]["pts"]
	var cum: PackedFloat32Array = map.edges[ei]["cum"]
	var best := {"s": 0.0, "t": Vector2(0, -1), "d": INF}
	for i in pts.size() - 1:
		var a := Vector2(pts[i].x, pts[i].z)
		var ab := Vector2(pts[i + 1].x, pts[i + 1].z) - a
		var l2 := ab.length_squared()
		if l2 < 0.000001:
			continue
		var u := clampf((q - a).dot(ab) / l2, 0.0, 1.0)
		var d := q.distance_to(a + ab * u)
		if d < float(best["d"]):
			best = {"s": float(cum[i]) + u * sqrt(l2), "t": ab.normalized(), "d": d}
	return best

# On a depot's concrete the truck has room to turn round. When the way back is much shorter than driving on, says so;
# otherwise the guidance is the usual one for the depot's road.
func update_yard(map: RoadMap, pos: Vector2, yaw: float, edge: int, goal: Dictionary) -> Dictionary:
	if edge >= 0 and int(goal.get("edge", -1)) != edge:
		var st := station(map, edge, pos)
		var fwd: bool = (st["t"] as Vector2).dot(heading(yaw)) >= 0.0
		var k := "yard/%d/%d/%s" % [edge, 1 if fwd else 0, String(goal["node"])]
		if k != _yard_key:
			_yard_key = k
			var on := map.route_after(edge, fwd, String(goal["node"]))
			var back := {"ok": false} if bool(map.edges[edge]["oneway"]) else map.route_after(edge, not fwd, String(goal["node"]))
			# Both routes count the whole of this road; take off the part that lies behind the truck.
			var s := float(st["s"])
			var rest := float(map.edges[edge]["len"]) - s
			var on_m := float(on.get("length", 0.0)) - (s if fwd else rest)
			var back_m := float(back.get("length", 0.0)) - (rest if fwd else s)
			_yard_back = bool(back["ok"]) and (not bool(on["ok"]) or back_m + 200.0 < on_m)
			_yard_m = back_m + float(goal.get("tail_m", 0.0))
		if _yard_back:
			key = ""
			info = {"ok": true, "text": "Turn round at the yard, then %s to %s" % [_dist_text(_yard_m), String(goal.get("name", "the depot"))], "dist_m": _yard_m, "to_turn_m": 0.0, "turn": "uturn", "arrow": 2}
			return info
	return update(map, pos, yaw, edge, goal)

var _yard_key := ""
var _yard_back := false
var _yard_m := 0.0

# goal: {"node": String, "tail_m": float, "edge": int, "station_m": float, "name": String}
func update(map: RoadMap, pos: Vector2, yaw: float, edge: int, goal: Dictionary) -> Dictionary:
	var gname := String(goal.get("name", "the depot"))
	if edge < 0:
		info = {"ok": false, "text": "Get back on the road", "dist_m": float(info.get("dist_m", 0.0)), "to_turn_m": 0.0, "turn": "off", "arrow": 0}
		return info
	var e: Dictionary = map.edges[edge]
	var st := station(map, edge, pos)
	var fwd: bool = (st["t"] as Vector2).dot(heading(yaw)) >= 0.0
	if e["kind"] == "street":                            # residential streets are on no route
		key = ""
		info = {"ok": false, "text": "Small street: drive back to the main road", "dist_m": 0.0, "to_turn_m": 0.0, "turn": "off", "arrow": 0}
		return info
	if int(goal.get("edge", -1)) == edge:
		var ahead := (float(goal["station_m"]) - float(st["s"])) * (1.0 if fwd else -1.0)
		var arrow := 0
		var text := "%s is %d m ahead" % [gname, int(roundf(ahead))]
		if absf(ahead) <= ARRIVED_M:
			text = "You have arrived at %s" % gname
		elif ahead < 0.0:
			text = "%s is %d m behind you: reverse" % [gname, int(roundf(-ahead))]
		key = "goal_edge"
		info = {"ok": true, "text": text, "dist_m": absf(ahead), "to_turn_m": 0.0, "turn": "arrive" if absf(ahead) <= ARRIVED_M else "straight", "arrow": arrow}
		return info
	if bool(e["oneway"]) and not fwd:
		key = ""
		info = {"ok": false, "text": "Wrong way: turn round when it is safe", "dist_m": 0.0, "to_turn_m": 0.0, "turn": "wrong_way", "arrow": 2}
		return info
	var k := "%d/%d/%s" % [edge, 1 if fwd else 0, String(goal["node"])]
	if k != key:
		key = k
		reroutes += 1
		var r := map.route_after(edge, fwd, String(goal["node"]))
		steps = r["steps"] if r["ok"] else []
		if not r["ok"]:
			info = {"ok": false, "text": "No legal route to %s from here" % gname, "dist_m": 0.0, "to_turn_m": 0.0, "turn": "none", "arrow": 0}
			return info
	if steps.is_empty():
		return info
	var rem0 := (float(e["len"]) - float(st["s"])) if fwd else float(st["s"])
	var total := rem0
	for i in range(1, steps.size()):
		total += float(map.edges[int(steps[i]["e"])]["len"])
	total += float(goal.get("tail_m", 0.0))
	# Walk forward to the first transition that matters.
	var run := rem0
	var turn := "straight"
	var arrow := 0
	var to_turn := total
	for i in steps.size() - 1:
		var a: Dictionary = steps[i]
		var b: Dictionary = steps[i + 1]
		var deg := map.turn_degrees(int(a["e"]), bool(a["fwd"]), int(b["e"]), bool(b["fwd"]))
		var ka := String(map.edges[int(a["e"])]["kind"])
		var kb := String(map.edges[int(b["e"])]["kind"])
		var pa := map.edge_dir(int(a["e"]), bool(a["fwd"]), true)
		var pb := map.edge_dir(int(b["e"]), bool(b["fwd"]), false)
		var right := (pa.x * pb.y - pa.y * pb.x) > 0.0
		var found := ""
		if deg >= UTURN_FROM_DEG:
			found = "uturn"
		elif deg >= STRAIGHT_BELOW_DEG:
			found = "right" if right else "left"
		elif kb == "link" and ka != "link":
			found = "exit"
		elif ka == "link" and kb != "link":
			found = "merge"
		if found != "":
			turn = found
			to_turn = run
			arrow = {"left": -1, "right": 1, "uturn": 2, "exit": 1 if right else -1, "merge": 0}.get(found, 0)
			break
		run += float(map.edges[int(b["e"])]["len"])
	var text := ""
	if turn == "straight":
		text = "Continue %s to %s" % [_dist_text(total), gname]
	else:
		var verbs := {"left": "Turn left", "right": "Turn right", "uturn": "Make a U-turn", "exit": "Take the slip road", "merge": "Merge onto the highway"}
		var verb: String = verbs[turn]
		text = "%s in %s" % [verb, _dist_text(to_turn)]
	info = {"ok": true, "text": text, "dist_m": total, "to_turn_m": to_turn, "turn": turn, "arrow": arrow}
	return info

static func _dist_text(m: float) -> String:
	if m >= 1000.0:
		return "%.1f km" % (m / 1000.0)
	return "%d m" % (int(roundf(m / 10.0)) * 10 if m >= 100.0 else int(roundf(m)))
