extends RefCounted
# Static axle loads of a two-axle rigid on level ground. Integer kg and integer mm only, so
# every result is exact and repeatable. Cargo is a single mass at `dist_mm` behind the front axle.
# Suspension sharing, braking transfer and articulated combinations are out of scope here.

# Returns {"ok", "front", "rear", "gross", "error"}. Rounds the rear share half up to a whole kg.
static func loads(empty_front_kg: int, empty_rear_kg: int, cargo_kg: int, dist_mm: int, wheelbase_mm: int) -> Dictionary:
	if cargo_kg < 0 or wheelbase_mm <= 0 or dist_mm < 0 or dist_mm > wheelbase_mm:
		return {"ok": false, "front": 0, "rear": 0, "gross": 0, "error": "cargo position is outside the deck"}
	var extra_rear: int = (cargo_kg * dist_mm * 2 + wheelbase_mm) / (2 * wheelbase_mm)
	var front := empty_front_kg + cargo_kg - extra_rear
	var rear := empty_rear_kg + extra_rear
	return {"ok": true, "front": front, "rear": rear, "gross": front + rear, "error": ""}

# Adds a pass/fail verdict against the vehicle's caps. `problems` is empty when everything fits.
static func check(spec, cargo_kg: int, dist_mm: int) -> Dictionary:
	var r := loads(spec.front_empty_kg, spec.rear_empty_kg, cargo_kg, dist_mm, spec.wheelbase_mm())
	r["problems"] = []
	r["ok_load"] = false
	if not r["ok"]:
		r["problems"].append(r["error"])
		return r
	if r["front"] > spec.front_cap_kg:
		r["problems"].append("Front axle overload: %d kg is over the %d kg cap" % [r["front"], spec.front_cap_kg])
	if r["rear"] > spec.rear_cap_kg:
		r["problems"].append("Rear axle overload: %d kg is over the %d kg cap" % [r["rear"], spec.rear_cap_kg])
	if r["gross"] > spec.gvw_cap_kg:
		r["problems"].append("Gross weight %d kg is over the %d kg limit" % [r["gross"], spec.gvw_cap_kg])
	r["ok_load"] = r["problems"].is_empty()
	return r
