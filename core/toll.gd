extends RefCounted
# One toll plaza line across the road. A passage is detected once, gets a durable event id, and
# is debited to the payer through the ledger. The plaza re-arms only after the truck has moved
# `rearm_m` away from the line, so wobbling over the line, a retry or a reload cannot charge twice.

const Ledger = preload("res://core/ledger.gd")
const Money = preload("res://core/money.gd")

var plaza_id := "Y1"
var fee_paise := 18000
var line_z := 0.0
var rearm_m := 15.0
var armed := true
var seq := 0          # passages already created at this plaza for this career
var error := ""

func configure(id: String, def: Dictionary) -> void:
	plaza_id = id
	fee_paise = int(def.get("fee_paise", fee_paise))
	line_z = float(def.get("line_z", line_z))
	rearm_m = float(def.get("rearm_m", rearm_m))

# Call once per physics step with the previous and new z of the truck reference point.
# Returns {} when nothing happened, otherwise {"event": Dictionary, "result": ledger result}.
func update(prev_z: float, new_z: float, job_id: String, payer: String, ledger: Ledger, clock_min: int) -> Dictionary:
	if not armed:
		if absf(new_z - line_z) >= rearm_m:
			armed = true
		return {}
	var a := prev_z - line_z
	var b := new_z - line_z
	if not ((a < 0.0 and b >= 0.0) or (a > 0.0 and b <= 0.0)):
		return {}
	seq += 1
	armed = false
	var event := {
		"event_id": "%s/%s/%02d" % [job_id, plaza_id, seq],
		"kind": "toll_pass",
		"job_id": job_id,
		"plaza": plaza_id,
		"direction": "out" if new_z < prev_z else "back",
		"fee_paise": fee_paise,
		"payer": payer,
	}
	return {"event": event, "result": post_event(event, ledger, clock_min)}

# Applies one toll_pass message. The first time it creates one expense, a replay changes nothing,
# and the same id with different content is a conflict that is logged and rejected.
static func post_event(event: Dictionary, ledger: Ledger, clock_min: int) -> Dictionary:
	if event.get("kind") != "toll_pass" or not Money.is_whole(event.get("fee_paise")) or int(event["fee_paise"]) <= 0:
		return {"status": "invalid", "entry": {}}
	for k in ["event_id", "job_id", "plaza", "payer", "direction"]:
		if typeof(event.get(k)) != TYPE_STRING or String(event[k]).is_empty():
			return {"status": "invalid", "entry": {}}
	var reason := "toll %s %s" % [event["plaza"], event["direction"]]
	return ledger.post(event["event_id"], event["payer"], -int(event["fee_paise"]), event["job_id"], reason, clock_min)

func to_dict() -> Dictionary:
	return {"plaza": plaza_id, "armed": armed, "seq": seq}

func from_dict(d: Dictionary) -> bool:
	if d.get("plaza") != plaza_id or typeof(d.get("armed")) != TYPE_BOOL or not Money.is_whole(d.get("seq")) or int(d["seq"]) < 0:
		error = "toll state is invalid"
		return false
	armed = d["armed"]
	seq = int(d["seq"])
	error = ""
	return true
