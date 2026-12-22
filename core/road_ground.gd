extends RefCounted
# Puts a Vehicle on the compiled map: which surface each axle stands on, the slope between them, and the grip and
# governor that follow from it. Used by the road scene, the autopilot tests and the road benchmark, so all of them
# drive on the same ground.

const RoadMap = preload("res://core/road_map.gd")
const Vehicle = preload("res://core/vehicle.gd")
const Junctions = preload("res://core/junctions.gd")

const OFF_ROAD_MPS := 6.0              # game value: the truck crawls on the verge
const OFF_ROAD_GRIP := 0.7             # share of the road's friction that remains off the surface

# Reads the ground under both axles. Does not change the vehicle.
static func sample(map: RoadMap, veh: Vehicle) -> Dictionary:
	var f := veh.forward_vec(veh.yaw)
	var wb := veh.spec.wheelbase_m
	var rear := veh.pos - f * veh.spec.ref_to_rear
	var front := rear + f * wb
	var sr := map.surface(rear.x, rear.y, veh.ref_y, veh.ref_edge)
	var sf := map.surface(front.x, front.y, veh.ref_y if not is_nan(veh.ref_y) else float(sr["y"]), veh.ref_edge)
	for hit: Array in [[sr, rear], [sf, front]]:                       # the rounded corner between two roads is tarmac too
		if not bool(hit[0]["road"]):
			var c := Junctions.corner(map, hit[1].x, hit[1].y)
			if not c.is_empty() and (is_nan(veh.ref_y) or absf(float(c["y"]) - veh.ref_y) < 1.5):
				hit[0]["y"] = c["y"]
				hit[0]["road"] = true
	var yr := float(sr["y"])
	var yf := float(sf["y"])
	var s := sf if bool(sf["road"]) else sr
	return {
		"y": (yr + yf) * 0.5, "y_front": yf, "y_rear": yr,
		"grade": atan2(yf - yr, wb),
		"road": bool(sr["road"]) or bool(sf["road"]), "both_on_road": bool(sr["road"]) and bool(sf["road"]),
		"edge": int(s["edge"]), "seg": int(s["seg"]), "lat": float(s["lat"]),
	}

# Updates ref_y, slope, grip and the governor from the ground. Call once per physics step, after Vehicle.step.
static func apply(map: RoadMap, veh: Vehicle, wet: bool, top_mps: float, wetness := -1.0) -> Dictionary:
	var g := sample(map, veh)
	veh.ref_y = float(g["y"])
	veh.ref_edge = int(g["edge"]) if bool(g["road"]) else -1
	veh.grade = float(g["grade"])
	# `wetness` (0 dry to 1 wet, from the weather) blends the two friction values; without it the on/off flag decides.
	var base := lerpf(veh.spec.mu_dry, veh.spec.mu_wet, clampf(wetness, 0.0, 1.0)) if wetness >= 0.0 else (veh.spec.mu_wet if wet else veh.spec.mu_dry)
	base *= veh.grip_k
	g["apron"] = not bool(g["road"]) and map.on_apron(veh.pos)
	var on := bool(g["road"]) or bool(g["apron"])                    # the concrete in front of a depot holds like the road
	veh.mu = base if on else base * OFF_ROAD_GRIP
	veh.speed_limit = top_mps if on else OFF_ROAD_MPS
	return g

# Puts the truck on a road point heading along `heading` ((x, z) unit vector), at rest with the brake released.
static func place(map: RoadMap, veh: Vehicle, p: Vector3, heading: Vector2) -> void:
	var yaw := atan2(-heading.x, -heading.y)
	veh.yaw = yaw
	veh.pos = Vector2(p.x, p.z) + veh.forward_vec(yaw) * veh.spec.ref_to_rear      # p is the rear axle
	veh.speed = 0.0
	veh.wheel = 0.0
	veh.brake_level = 0.0
	veh.parked = false
	veh.reverse = false
	veh.ref_y = p.y
	veh.ref_edge = -1
	veh.grade = 0.0
