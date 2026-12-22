extends RefCounted
# Ambient traffic on the two NH 48 carriageways. Pure simulation, no scene nodes: the road scene draws what this
# decides (core/traffic_view.gd) and the tests run it headless.
#
# Each carriageway is one polyline (a "chain") and every vehicle is a position `s` along it plus a lateral offset
# `lat` (metres to the left of the centreline). Vehicles follow the Intelligent Driver Model (a smooth car-following
# law: free-road acceleration, braking for the vehicle ahead), keep left, and overtake on the right when stuck behind
# something slower and the next lane is clear. The player's truck is treated as just another vehicle on its
# carriageway, so traffic brakes for it, queues behind it and goes round it. A vehicle that reaches the end of the
# pilot is re-spawned at the start once the entry is clear and the player is not watching.
#
# Speeds, sizes and the mix are game values in data/traffic.json, not traffic-survey data. Traffic is simulated at a
# fixed 30 Hz inside the physics step and rendered with a little extrapolation. Distant vehicles are only simulated,
# never drawn, and only vehicles near the truck have a collision box.

const Data = preload("res://core/data.gd")
const RoadMap = preload("res://core/road_map.gd")
const Collision = preload("res://core/collision.gd")

const CHAINS := [["nb_in", "nb_out", "NH 48 toward Chitradurga"], ["sb_in", "sb_out", "NH 48 toward Tumakuru"]]
const FAR_M := 340.0                        # beyond the distance at which vehicles are drawn (core/traffic_view.gd)
const FAR_TICKS := 6
const BOX_RADIUS_M := 150.0
const PLAYER_LANE_RANGE_M := 10.5
const RESPAWN_CLEAR_M := 120.0         # the entry must be this far from the player to re-spawn there
const HOLD_AFTER_HIT_S := 5.0

var chains: Array = []
var vehicles: Array = []
var kinds := {}
var lane_lat: Array = [3.5, 0.0, -3.5]
var density_name := "medium"
var density_per_km := 8.0
var headway_s := 1.4
var min_gap_m := 3.0
var tick_s := 1.0 / 30.0
var world: Collision = null
var rng := RandomNumberGenerator.new()
var player_pos := Vector2(1.0e6, 1.0e6)
var stats := {"ticks": 0, "lane_changes": 0, "respawns": 0, "hits": 0, "max_ms": 0.0}
var error := ""
var window_m := 0.0                    # above 0 (long map): only the stretch this far either side of the player has traffic
var towns: Array = []                  # two-way town roads with their own traffic, from the job file
var _acc := 0.0
var _next_id := 1
var _by_box := {}
var _shares: Array = []
var _share_total := 0.0

# ---------------------------------------------------------------- setup
func setup(map: RoadMap, seed_in: int, density: String = "", opts: Dictionary = {}) -> bool:
	error = ""
	window_m = float(opts.get("window_m", 0.0))
	towns = opts.get("towns", [])
	var d := Data.load_json("res://data/traffic.json")
	if not d["ok"]:
		error = String(d["error"])
		return false
	var cfg: Dictionary = d["data"]
	kinds = (cfg["kinds"] as Dictionary).duplicate(true)             # the loader's copy is shared, so work on our own
	for k in kinds:
		var whole: Array = []
		for x in kinds[k]["lanes"]:                                  # JSON numbers are floats; Array.has(1) would miss 1.0
			whole.append(int(x))
		kinds[k]["lanes"] = whole
	lane_lat = cfg["lane_left_off_m"]
	headway_s = float(cfg["headway_s"])
	min_gap_m = float(cfg["min_gap_m"])
	tick_s = 1.0 / float(cfg["tick_hz"])
	_shares.clear()
	_share_total = 0.0
	for k in kinds:
		_share_total += float(kinds[k]["share"])
		_shares.append([String(k), _share_total])
	chains.clear()
	for c: Array in CHAINS:
		var ch := _build_chain(map, String(c[0]), String(c[1]), String(c[2]))
		if ch.is_empty():
			error = "no route along %s" % c[2]
			return false
		chains.append(ch)
	for tw: Dictionary in towns:
		for dir in 2:
			var nodes: Array = tw["nodes"]
			var ch := _build_chain(map, String(nodes[dir]), String(nodes[1 - dir]), String(tw["name"]))
			if ch.is_empty():
				error = "no route along %s" % tw["name"]
				return false
			ch["town"] = tw
			chains.append(ch)
	rng.seed = seed_in
	set_density(density if density != "" else String(cfg["default_density"]))
	return true

func _build_chain(map: RoadMap, from_node: String, to_node: String, nm: String) -> Dictionary:
	var r := map.route(from_node, to_node)
	if not r["ok"] or r["steps"].is_empty():
		return {}
	var pts := PackedVector3Array()
	for st: Dictionary in r["steps"]:
		var ep: PackedVector3Array = map.edges[int(st["e"])]["pts"]
		var n := ep.size()
		for k in n:
			var p := ep[k if st["fwd"] else n - 1 - k]
			if pts.size() > 0 and Vector2(pts[pts.size() - 1].x - p.x, pts[pts.size() - 1].z - p.z).length() < 0.5:
				continue
			pts.append(p)
	var cum := PackedFloat32Array()
	cum.resize(pts.size())
	var s := 0.0
	for i in pts.size():
		if i > 0:
			s += Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).length()
		cum[i] = s
	var tans := PackedVector2Array()
	tans.resize(pts.size())
	for i in pts.size():
		var a := Vector2(pts[i].x - pts[maxi(i - 1, 0)].x, pts[i].z - pts[maxi(i - 1, 0)].z)
		var b := Vector2(pts[mini(i + 1, pts.size() - 1)].x - pts[i].x, pts[mini(i + 1, pts.size() - 1)].z - pts[i].z)
		var t := (a.normalized() if a.length() > 0.0001 else Vector2.ZERO) + (b.normalized() if b.length() > 0.0001 else Vector2.ZERO)
		tans[i] = t.normalized() if t.length() > 0.0001 else Vector2(0, -1)
	return {"name": nm, "pts": pts, "cum": cum, "tan": tans, "len": s, "hint": 0, "pp": {"valid": false}}

func attach_world(w: Collision) -> void:
	world = w
	for v: Dictionary in vehicles:
		_add_box(v)

func set_density(name: String) -> void:
	_clear_vehicles()
	var cfg: Dictionary = Data.load_json("res://data/traffic.json")["data"]
	if not cfg["density"].has(name):
		name = String(cfg["default_density"])
	density_name = name
	density_per_km = float(cfg["density"][name])
	for ci in chains.size():
		if window_m > 0.0:                               # filled around the player as soon as it is known where that is
			continue
		var want := int(roundf(density_per_km * float(chains[ci]["len"]) / 1000.0))
		var tries := 0
		var have := 0
		while have < want and tries < want * 30:
			tries += 1
			if _spawn(ci, rng.randf() * (float(chains[ci]["len"]) - 40.0) + 10.0, false):
				have += 1

func lat_of(ch: Dictionary, lane: int) -> float:
	return float(ch["town"].get("lat_m", 1.8)) if ch.has("town") else float(lane_lat[lane])

func _lane_for(ch: Dictionary, kd: Dictionary) -> int:
	return 0 if ch.has("town") else int(kd["lanes"][rng.randi() % (kd["lanes"] as Array).size()])

func _speed_for(ch: Dictionary, kd: Dictionary) -> float:
	var v := rng.randf_range(float(kd["kmh"][0]), float(kd["kmh"][1])) / 3.6
	return minf(v, float(ch["town"]["kmh"]) / 3.6 * rng.randf_range(0.8, 1.1)) if ch.has("town") else v

func _kind_for(ch: Dictionary) -> String:
	if not ch.has("town") or rng.randf() < 0.4:
		return _pick_kind()
	return ["bike", "bike", "bike", "auto", "auto", "car", "van"][rng.randi() % 7]

# Long map: how many vehicles a chain keeps near the player, and where along it they may appear.
func _want(ch: Dictionary) -> int:
	var per_km := density_per_km
	if ch.has("town"):
		per_km *= float(ch["town"]["density"]) / 8.0
	return int(roundf(per_km * minf(2.0 * window_m, float(ch["len"])) / 1000.0))

# Fills the stretch round the player at once: at the start, and after the truck was put down somewhere else.
func _fill(ci: int, s0: float) -> void:
	var ch: Dictionary = chains[ci]
	var have := 0
	for v: Dictionary in vehicles:
		if int(v["chain"]) == ci:
			if bool(v["alive"]) and absf(float(v["s"]) - s0) > window_m:
				_retire(v)
			have += 1
	var lo := maxf(s0 - window_m, 10.0)
	var hi := minf(s0 + window_m, float(ch["len"]) - 30.0)
	for v: Dictionary in vehicles:
		if int(v["chain"]) == ci and not bool(v["alive"]):
			_place(v, ci, rng.randf_range(lo, hi), 60.0, 0.9)
	var tries := 0
	while have < _want(ch) and tries < 200:
		tries += 1
		if _spawn(ci, rng.randf_range(lo, hi), false):
			have += 1

# Brings a retired vehicle back on the road at `s`, as a new one. False when that spot is taken or too close to the player.
func _place(v: Dictionary, ci: int, s: float, clear_m: float, speed_k: float) -> bool:
	var ch: Dictionary = chains[ci]
	var kind := _kind_for(ch)
	var kd: Dictionary = kinds[kind]
	var lane := _lane_for(ch, kd)
	var lat := lat_of(ch, lane)
	var cp := _chain_point(ch, s, lat, int(ch["hint"]))
	var at := Vector2(cp["p"].x, cp["p"].z)
	if at.distance_to(player_pos) < clear_m or not _spot_free(ci, s, lat, float(kd["len"]), float(kd["wid"]), 25.0):
		return false
	var vdes := _speed_for(ch, kd)
	v.merge({"kind": kind, "lane": lane, "lat": lat, "lat_to": lat, "s": s, "seg": int(cp["i"]), "v": vdes * speed_k, "vdes": vdes, "len": float(kd["len"]),
		"wid": float(kd["wid"]), "hold": 0.0, "variant": rng.randi() % 6, "at": at, "alive": true}, true)
	if world != null:
		world.remove_box(String(v["box"]))
		_add_box(v)
	return true

# Long map: a retired vehicle comes back at the edge of the stretch, slow ones ahead of the player and fast ones behind.
func _respawn_edge(v: Dictionary, h: float) -> void:
	v["wait"] = float(v["wait"]) - h
	if float(v["wait"]) > 0.0:
		return
	v["wait"] = 0.5
	var ci := int(v["chain"])
	var ch: Dictionary = chains[ci]
	if bool(ch.get("far", true)):
		return
	var s0 := float(ch["s0"])
	var s := s0 + window_m * (0.93 if rng.randf() < 0.62 else -0.93)
	if s < 6.0:
		s = 6.0
	elif s > float(ch["len"]) - 40.0:
		s = maxf(s0 - window_m * 0.93, 6.0)
	if _place(v, ci, s, FAR_M, 0.9):
		stats["respawns"] = int(stats["respawns"]) + 1

func _clear_vehicles() -> void:
	if world != null:
		for v: Dictionary in vehicles:
			world.remove_box(String(v["box"]))
	vehicles.clear()
	_by_box.clear()

func _pick_kind() -> String:
	var x := rng.randf() * _share_total
	for pair: Array in _shares:
		if x <= float(pair[1]):
			return String(pair[0])
	return String(_shares[0][0])

func _spot_free(ci: int, s: float, lat: float, ln: float, wd: float, margin: float) -> bool:
	for o: Dictionary in vehicles:
		if int(o["chain"]) != ci or not bool(o["alive"]):
			continue
		if absf(float(o["lat"]) - lat) < (float(o["wid"]) + wd) * 0.5 + 0.6 and absf(float(o["s"]) - s) < (float(o["len"]) + ln) * 0.5 + margin:
			return false
	return true

func _spawn(ci: int, s: float, at_entry: bool) -> bool:
	var ch: Dictionary = chains[ci]
	var kind := _kind_for(ch)
	var kd: Dictionary = kinds[kind]
	var lane := _lane_for(ch, kd)
	var lat := lat_of(ch, lane)
	if not _spot_free(ci, s, lat, float(kd["len"]), float(kd["wid"]), 28.0):
		return false
	var p := _chain_point(ch, s, 0, int(ch["hint"]))
	if Vector2(p["p"].x, p["p"].z).distance_to(player_pos) < 60.0:
		return false
	var vdes := _speed_for(ch, kd)
	var v := {"id": _next_id, "box": "ai_%d" % _next_id, "kind": kind, "chain": ci, "lane": lane, "lat": lat, "lat_to": lat,
		"s": s, "v": vdes * (0.4 if at_entry else 0.9), "vdes": vdes, "len": float(kd["len"]), "wid": float(kd["wid"]),
		"seg": int(p["i"]), "hold": 0.0, "variant": rng.randi() % 6, "alive": true, "lc_t": rng.randf() * 1.2, "wait": 0.0, "at": Vector2(p["p"].x, p["p"].z)}
	_next_id += 1
	vehicles.append(v)
	_by_box[v["box"]] = v
	_add_box(v)
	return true

func _add_box(v: Dictionary) -> void:
	if world == null:
		return
	var ps := pose(v)
	var p: Vector3 = ps["p"]
	if Vector2(p.x, p.z).distance_squared_to(player_pos) > BOX_RADIUS_M * BOX_RADIUS_M:
		return                                   # too far to touch; _sync_boxes adds it when the player comes near
	world.add_obb(String(v["box"]), p.x, p.z, float(v["len"]) * 0.5, float(v["wid"]) * 0.5, float(ps["yaw"]), p.y - 0.5, p.y + 3.6)

# ---------------------------------------------------------------- geometry
# Point on a chain `s` metres along, with `lat` metres to the left of the centreline: {"p", "t", "y"}.
func _chain_point(ch: Dictionary, s: float, lat: float, hint := 0) -> Dictionary:
	var pts: PackedVector3Array = ch["pts"]
	var cum: PackedFloat32Array = ch["cum"]
	var tans: PackedVector2Array = ch["tan"]
	var n := pts.size()
	var i := clampi(hint, 0, n - 2)
	s = clampf(s, 0.0, float(ch["len"]))
	while i < n - 2 and cum[i + 1] < s:
		i += 1
	while i > 0 and cum[i] > s:
		i -= 1
	var l := cum[i + 1] - cum[i]
	var u := 0.0 if l < 0.0001 else clampf((s - cum[i]) / l, 0.0, 1.0)
	var t := tans[i].lerp(tans[i + 1], u)
	t = t.normalized() if t.length() > 0.0001 else tans[i]
	var p := pts[i].lerp(pts[i + 1], u)
	return {"p": Vector3(p.x + t.y * lat, p.y, p.z - t.x * lat), "t": t, "i": i}

# Where to draw a vehicle: {"p": Vector3, "yaw": float, "t": Vector2}, extrapolated by the time left over since the last tick.
func pose(v: Dictionary) -> Dictionary:
	var ch: Dictionary = chains[int(v["chain"])]
	var s := float(v["s"]) + float(v["v"]) * _acc
	var cp := _chain_point(ch, s, float(v["lat"]), int(v["seg"]))
	v["seg"] = int(cp["i"])
	var t: Vector2 = cp["t"]
	var half := float(v["len"]) * 0.36                                  # front and rear axle: the body follows the slope of the road
	var rise := (_chain_point(ch, s + half, 0.0, int(v["seg"]))["p"] as Vector3).y - (_chain_point(ch, s - half, 0.0, int(v["seg"]))["p"] as Vector3).y
	return {"p": cp["p"], "yaw": atan2(-t.x, -t.y), "t": t, "pitch": atan2(rise, half * 2.0)}

# Nearest point of a chain to a plan position: {"s", "lat", "t", "d"}.
func project(ci: int, q: Vector2) -> Dictionary:
	var ch: Dictionary = chains[ci]
	var pts: PackedVector3Array = ch["pts"]
	var best := _scan(ch, q, maxi(int(ch["hint"]) - 30, 0), mini(int(ch["hint"]) + 30, pts.size() - 2))
	# Far from the line the whole of it is searched, unless the last search was close by: then the answer is close by too.
	if window_m > 0.0:
		# On a long chain the nearest point is followed from one place to the next; only a jump searches all of it.
		if not ch.has("q") or (ch["q"] as Vector2).distance_squared_to(q) > 40000.0:
			best = _scan(ch, q, 0, pts.size() - 2)
		else:
			var guard := 0
			while guard < 12 and int(best["i"]) != int(ch["hint"]) and absi(int(best["i"]) - int(ch["hint"])) >= 30:
				guard += 1
				ch["hint"] = int(best["i"])
				best = _scan(ch, q, maxi(int(ch["hint"]) - 30, 0), mini(int(ch["hint"]) + 30, pts.size() - 2))
	elif float(best["d"]) > 14.0 and (not ch.has("q") or (ch["q"] as Vector2).distance_squared_to(q) > 100.0):
		best = _scan(ch, q, 0, pts.size() - 2)
	ch["q"] = q
	ch["hint"] = int(best["i"])
	return best

func _scan(ch: Dictionary, q: Vector2, lo: int, hi: int) -> Dictionary:
	var pts: PackedVector3Array = ch["pts"]
	var cum: PackedFloat32Array = ch["cum"]
	var tans: PackedVector2Array = ch["tan"]
	var best := {"i": lo, "s": 0.0, "lat": 0.0, "t": Vector2(0, -1), "d": INF}
	for i in range(lo, hi + 1):
		var a := Vector2(pts[i].x, pts[i].z)
		var ab := Vector2(pts[i + 1].x, pts[i + 1].z) - a
		var l2 := ab.length_squared()
		var u := 0.0 if l2 < 0.000001 else clampf((q - a).dot(ab) / l2, 0.0, 1.0)
		var foot := a + ab * u
		var d := q.distance_to(foot)
		if d < float(best["d"]):
			var t := tans[i].lerp(tans[i + 1], u).normalized()
			best = {"i": i, "s": float(cum[i]) + u * sqrt(l2), "lat": (q - foot).dot(Vector2(t.y, -t.x)), "t": t, "d": d}
	return best

# ---------------------------------------------------------------- simulation
# `pl`: {"pos": Vector2, "yaw": float, "speed": float, "hw": half width, "hl": half length}.
func step(dt: float, pl: Dictionary) -> void:
	if vehicles.is_empty() and (window_m <= 0.0 or density_per_km <= 0.0):
		return
	player_pos = pl["pos"]
	_acc += dt
	var n := 0
	while _acc >= tick_s and n < 4:
		_acc -= tick_s
		n += 1
		_tick(tick_s, pl)
	if n == 4:
		_acc = 0.0

func _tick(h: float, pl: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	stats["ticks"] = int(stats["ticks"]) + 1
	var f := Vector2(-sin(float(pl["yaw"])), -cos(float(pl["yaw"])))
	for ci in chains.size():
		var ch: Dictionary = chains[ci]
		# A carriageway the player is far from cannot become relevant within a few ticks (30 m at most), so it is
		# only searched for the player every eighth tick instead of every one.
		if int(ch.get("skip", 0)) > 0:
			ch["skip"] = int(ch["skip"]) - 1
		else:
			var pr := project(ci, pl["pos"])
			var on := absf(float(pr["lat"])) <= PLAYER_LANE_RANGE_M and float(pr["d"]) <= PLAYER_LANE_RANGE_M
			ch["pp"] = {"valid": on, "s": float(pr["s"]), "lat": float(pr["lat"]),
				"v": float(pl["speed"]) * f.dot(pr["t"]), "hw": float(pl["hw"]), "hl": float(pl["hl"])}
			ch["skip"] = 7 if float(pr["d"]) > 45.0 else 0
			if window_m > 0.0:
				var was := float(ch.get("s0", INF))
				var far := float(pr["d"]) > window_m
				if not far and (bool(ch.get("far", true)) or absf(was - float(pr["s"])) > 200.0):
					_fill(ci, float(pr["s"]))
				ch["s0"] = float(pr["s"])
				ch["far"] = far
				if far:
					for v: Dictionary in vehicles:
						if int(v["chain"]) == ci and bool(v["alive"]):
							_retire(v)
		if window_m > 0.0 and bool(ch.get("far", true)):
			continue
		var order: Array = []
		for v: Dictionary in vehicles:
			if int(v["chain"]) == ci and bool(v["alive"]):
				order.append(v)
		order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["s"] < b["s"])
		for k in order.size():
			var v: Dictionary = order[k]
			# Beyond FAR_M a vehicle decides (speed, lane) every FAR_TICKS ticks, a different few on each tick, and
			# keeps its speed in between. It still moves on every tick, so gaps to its neighbours stay exact.
			if (v.get("at", player_pos) as Vector2).distance_squared_to(player_pos) < FAR_M * FAR_M:
				_drive(v, order, k, ch, h, h)
			elif (int(stats["ticks"]) + int(v["id"])) % FAR_TICKS == 0:
				_drive(v, order, k, ch, h, h * FAR_TICKS)
			else:
				v["s"] += v["v"] * h
		for v: Dictionary in order:
			if float(v["s"]) > float(ch["len"]) - 8.0 or (window_m > 0.0 and absf(float(v["s"]) - float(ch["s0"])) > window_m):
				_retire(v)
	for v: Dictionary in vehicles:
		if not bool(v["alive"]):
			if window_m > 0.0:
				_respawn_edge(v, h)
			else:
				_try_respawn(v, h)
	_sync_boxes()
	stats["max_ms"] = maxf(float(stats["max_ms"]), float(Time.get_ticks_usec() - t0) / 1000.0)

func _overlap(a: Dictionary, b: Dictionary) -> bool:
	return absf(float(a["lat"]) - float(b["lat"])) < (float(a["wid"]) + float(b["wid"])) * 0.5 + 0.35

# `h` is how far the vehicle moves on now, `think` the time since it last decided anything.
func _drive(v: Dictionary, order: Array, k: int, ch: Dictionary, h: float, think: float) -> void:
	var pp: Dictionary = ch["pp"]
	var gap := INF
	var vl := 0.0
	for j in range(k + 1, mini(k + 8, order.size())):
		var o: Dictionary = order[j]
		if _overlap(v, o):
			gap = float(o["s"]) - float(v["s"]) - (float(v["len"]) + float(o["len"])) * 0.5
			vl = float(o["v"])
			break
	if bool(pp["valid"]) and float(pp["s"]) > float(v["s"]) and absf(float(pp["lat"]) - float(v["lat"])) < float(v["wid"]) * 0.5 + float(pp["hw"]) + 0.4:
		var g := float(pp["s"]) - float(v["s"]) - (float(v["len"]) * 0.5 + float(pp["hl"]))
		if g < gap:
			gap = g
			vl = float(pp["v"])
	var kd: Dictionary = kinds[v["kind"]]
	var a := float(kd["accel"])
	var b := float(kd["decel"])
	var vv := float(v["v"])
	var vdes := float(v["vdes"])
	var acc := a * (1.0 - pow(vv / vdes, 4.0))
	if gap < INF:
		var s_star := min_gap_m + maxf(0.0, vv * headway_s + vv * (vv - vl) / (2.0 * sqrt(a * b)))
		acc -= a * pow(s_star / maxf(gap, 0.1), 2.0)
		if gap < 0.5 and vv > vl:
			acc = -9.0
	acc = clampf(acc, -9.0, a)
	if float(v["hold"]) > 0.0:
		v["hold"] = float(v["hold"]) - think
		vv = 0.0
	else:
		vv = maxf(vv + acc * think, 0.0)
	v["v"] = vv
	v["s"] = float(v["s"]) + vv * h
	v["lc_t"] = float(v["lc_t"]) - think
	if float(v["lc_t"]) <= 0.0:
		v["lc_t"] = 0.6 + rng.randf() * 0.6
		_consider_lane_change(v, order, ch, gap, vl)
	v["lat"] = move_toward(float(v["lat"]), float(v["lat_to"]), 1.1 * think)

func _lane_free(v: Dictionary, order: Array, ch: Dictionary, lat: float) -> bool:
	var pp: Dictionary = ch["pp"]
	for o: Dictionary in order:
		if o == v:
			continue
		if absf(float(o["lat"]) - lat) < (float(o["wid"]) + float(v["wid"])) * 0.5 + 0.8 or absf(float(o["lat_to"]) - lat) < (float(o["wid"]) + float(v["wid"])) * 0.5 + 0.8:
			var ds := float(o["s"]) - float(v["s"])
			var half := (float(o["len"]) + float(v["len"])) * 0.5
			if ds > -(half + 6.0 + maxf(0.0, float(o["v"]) - float(v["v"])) * 2.0) and ds < half + 12.0 + maxf(0.0, float(v["v"]) - float(o["v"])) * 1.5:
				return false
	if bool(pp["valid"]) and absf(float(pp["lat"]) - lat) < float(v["wid"]) * 0.5 + float(pp["hw"]) + 0.8:
		var ds := float(pp["s"]) - float(v["s"])
		if ds > -(float(pp["hl"]) + float(v["len"]) * 0.5 + 8.0) and ds < float(pp["hl"]) + float(v["len"]) * 0.5 + 14.0:
			return false
	return true

func _consider_lane_change(v: Dictionary, order: Array, ch: Dictionary, gap: float, vl: float) -> void:
	if ch.has("town") or float(v["hold"]) > 0.0 or absf(float(v["lat"]) - float(v["lat_to"])) > 0.3:
		return
	var kd: Dictionary = kinds[v["kind"]]
	var lanes: Array = kd["lanes"]
	var lane := int(v["lane"])
	var target := -1
	if gap < 45.0 and vl < float(v["vdes"]) - 2.5:
		for cand in [lane + 1, lane - 1]:
			if lanes.has(cand) and _lane_free(v, order, ch, float(lane_lat[cand])):
				target = cand
				break
	elif lane != int(kd["prefer"]) and gap > 70.0:
		var cand := lane + (-1 if lane > int(kd["prefer"]) else 1)
		if lanes.has(cand) and _lane_free(v, order, ch, float(lane_lat[cand])):
			target = cand
	if target >= 0:
		v["lane"] = target
		v["lat_to"] = float(lane_lat[target])
		v["lc_t"] = 6.0 + rng.randf() * 6.0              # no weaving: a vehicle stays in its new lane for a while
		stats["lane_changes"] = int(stats["lane_changes"]) + 1

func _retire(v: Dictionary) -> void:
	v["alive"] = false
	v["wait"] = 1.0 + rng.randf() * 3.0
	if world != null:
		world.remove_box(String(v["box"]))

# Retires every vehicle within `r` metres of a plan position (the truck was just put down there); they re-enter at the
# start of their road a few seconds later.
func clear_zone(centre: Vector2, r: float) -> void:
	for v: Dictionary in vehicles:
		if not bool(v["alive"]):
			continue
		var cp := _chain_point(chains[int(v["chain"])], float(v["s"]), float(v["lat"]), int(v["seg"]))
		if Vector2(cp["p"].x, cp["p"].z).distance_to(centre) < r:
			_retire(v)

func _try_respawn(v: Dictionary, h: float) -> void:
	v["wait"] = float(v["wait"]) - h
	if float(v["wait"]) > 0.0:
		return
	var ci := int(v["chain"])
	var ch: Dictionary = chains[ci]
	var kind := _pick_kind()
	var kd: Dictionary = kinds[kind]
	var lanes: Array = kd["lanes"]
	var lane := int(lanes[rng.randi() % lanes.size()])
	var lat := float(lane_lat[lane])
	var entry := _chain_point(ch, 6.0, lat)
	if Vector2(entry["p"].x, entry["p"].z).distance_to(player_pos) < RESPAWN_CLEAR_M:
		v["wait"] = 0.5
		return
	if not _spot_free(ci, 6.0, lat, float(kd["len"]), float(kd["wid"]), 30.0):
		v["wait"] = 0.5
		return
	var kmh_range: Array = kd["kmh"]
	var vdes := rng.randf_range(float(kmh_range[0]), float(kmh_range[1])) / 3.6
	v["kind"] = kind
	v["lane"] = lane
	v["lat"] = lat
	v["lat_to"] = lat
	v["s"] = 6.0
	v["seg"] = 0
	v["v"] = vdes * 0.7
	v["vdes"] = vdes
	v["len"] = float(kd["len"])
	v["wid"] = float(kd["wid"])
	v["hold"] = 0.0
	v["variant"] = rng.randi() % 6
	v["at"] = Vector2(entry["p"].x, entry["p"].z)
	v["alive"] = true
	stats["respawns"] = int(stats["respawns"]) + 1
	if world != null:
		world.remove_box(String(v["box"]))
		_add_box(v)

func _sync_boxes() -> void:
	var r2 := BOX_RADIUS_M * BOX_RADIUS_M
	for v: Dictionary in vehicles:
		if not bool(v["alive"]):
			continue
		if (v.get("at", player_pos) as Vector2).distance_squared_to(player_pos) > FAR_M * FAR_M and (int(stats["ticks"]) + int(v["id"])) % FAR_TICKS != 0:
			continue
		var ch: Dictionary = chains[int(v["chain"])]
		var cp := _chain_point(ch, float(v["s"]), float(v["lat"]), int(v["seg"]))
		var p: Vector3 = cp["p"]
		v["seg"] = int(cp["i"])
		v["at"] = Vector2(p.x, p.z)
		if world == null:
			continue
		# Only vehicles near the player have a box. One that drives away must take its box off the road: a box left where
		# it was last moved is an invisible wall for the player.
		if Vector2(p.x, p.z).distance_squared_to(player_pos) > r2:
			world.remove_box(String(v["box"]))
			continue
		if not world.has_box(String(v["box"])):
			_add_box(v)
			continue
		var t: Vector2 = cp["t"]
		world.move_obb(String(v["box"]), p.x, p.z, atan2(-t.x, -t.y), p.y - 0.5, p.y + 3.6)

# The player hit this vehicle (an "impact" event whose id starts with "ai_"): it stops for a few seconds.
func player_hit(box_id: String) -> void:
	if not _by_box.has(box_id):
		return
	var v: Dictionary = _by_box[box_id]
	v["hold"] = HOLD_AFTER_HIT_S
	v["v"] = 0.0
	stats["hits"] = int(stats["hits"]) + 1

# Alive vehicles within `radius` of a plan position, nearest first is not needed: the view just draws them all.
func near(centre: Vector2, radius: float) -> Array:
	var out: Array = []
	var r2 := radius * radius
	var wide := (radius + 40.0) * (radius + 40.0)
	for v: Dictionary in vehicles:
		if not v["alive"] or (v.get("at", centre) as Vector2).distance_squared_to(centre) > wide:       # "at" may be a few metres old
			continue
		var ch: Dictionary = chains[int(v["chain"])]
		var cp := _chain_point(ch, float(v["s"]), float(v["lat"]), int(v["seg"]))
		var p: Vector3 = cp["p"]
		if Vector2(p.x, p.z).distance_squared_to(centre) <= r2:
			out.append(v)
	return out

func count_alive() -> int:
	var n := 0
	for v: Dictionary in vehicles:
		if bool(v["alive"]):
			n += 1
	return n
