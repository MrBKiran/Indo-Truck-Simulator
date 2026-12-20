extends RefCounted
# One freight contract as an explicit state machine with a stable id such as "J01".
# Each transition changes one thing and is idempotent from the caller's side: unloading and
# settlement happen exactly once, and a repeated settlement returns the original receipt.

const Ledger = preload("res://core/ledger.gd")
const Money = preload("res://core/money.gd")

const STATES := ["offered", "accepted", "at_pickup", "loaded", "in_transit", "at_receiver", "delivered", "settled", "cancelled"]
const NEXT := {
	"offered": ["accepted", "cancelled"],
	"accepted": ["at_pickup", "cancelled"],
	"at_pickup": ["loaded", "cancelled"],
	"loaded": ["in_transit", "at_receiver"],
	"in_transit": ["at_receiver"],
	"at_receiver": ["delivered", "in_transit"],
	"delivered": ["settled"],
	"settled": [],
	"cancelled": [],
}

var id := "J01"
var mode := "employee"            # "employee": the driver is paid a fee. "owner": the owner books revenue.
var state := "offered"
var cargo_id := ""
var cargo_kg := 0
var cargo_pos_mm := 3500
var driver_fee_paise := 0
var owner_revenue_paise := 0
var load_minutes := 0
var unload_minutes := 0
var bay_rule := "tutorial"
var delivered_proof := ""          # set when the goods are unloaded; payment can be retried from it
var receipt_id := ""               # ledger entry id of the payment
var error := ""

static func make_id(seq: int) -> String:
	return "J%02d" % seq

func configure(job_id: String, job_def: Dictionary, cargo_def: Dictionary, job_mode: String = "") -> void:
	id = job_id
	mode = job_mode if job_mode != "" else String(job_def.get("mode", "employee"))
	cargo_id = String(job_def.get("cargo", ""))
	cargo_kg = int(cargo_def.get("kg", 0))
	driver_fee_paise = int(job_def.get("driver_fee_paise", 0))
	owner_revenue_paise = int(job_def.get("owner_revenue_paise", 0))
	load_minutes = int(job_def.get("load_minutes", 0))
	unload_minutes = int(job_def.get("unload_minutes", 0))
	bay_rule = String(job_def.get("bay_rule", "tutorial"))

func payer() -> String:
	return "employer" if mode == "employee" else "owner"

func payee() -> String:
	return "driver" if mode == "employee" else "owner"

func pay_amount() -> int:
	return driver_fee_paise if mode == "employee" else owner_revenue_paise

func can(to: String) -> bool:
	return NEXT.has(state) and NEXT[state].has(to)

func go(to: String) -> bool:
	if not can(to):
		return false
	state = to
	return true

func is_loaded_state() -> bool:
	return state in ["loaded", "in_transit", "at_receiver"]

# Unloads the goods. Returns false (and changes nothing) unless the truck is at the receiver.
func deliver() -> bool:
	if state != "at_receiver":
		return false
	state = "delivered"
	delivered_proof = id + "/delivery"
	return true

# Posts the one payment keyed by contract and payment type. Safe to call again.
func settle(ledger: Ledger, clock_min: int) -> Dictionary:
	if state != "delivered" and state != "settled":
		return {"status": "rejected", "entry": {}}
	var r := ledger.post(id + "/payment", payee(), pay_amount(), id, "freight payment", clock_min)
	if r["status"] == "created" or r["status"] == "replayed":
		state = "settled"
		receipt_id = String(r["entry"]["id"])
	return r

# Cancelling is only possible before the goods are loaded and never after payment.
func cancel() -> bool:
	return go("cancelled")

func to_dict() -> Dictionary:
	return {"id": id, "mode": mode, "state": state, "cargo_id": cargo_id, "cargo_kg": cargo_kg,
		"cargo_pos_mm": cargo_pos_mm, "driver_fee_paise": driver_fee_paise,
		"owner_revenue_paise": owner_revenue_paise, "load_minutes": load_minutes,
		"unload_minutes": unload_minutes, "bay_rule": bay_rule,
		"delivered_proof": delivered_proof, "receipt_id": receipt_id}

func from_dict(d: Dictionary) -> bool:
	var sid: Variant = d.get("id")
	if typeof(sid) != TYPE_STRING or not String(sid).begins_with("J") or String(sid).length() < 3:
		error = "contract id is invalid"
		return false
	if d.get("mode") not in ["employee", "owner"] or d.get("state") not in STATES:
		error = "contract mode or state is invalid"
		return false
	for k in ["cargo_kg", "cargo_pos_mm", "driver_fee_paise", "owner_revenue_paise", "load_minutes", "unload_minutes"]:
		if not Money.is_whole(d.get(k)) or int(d[k]) < 0:
			error = "contract field %s is invalid" % k
			return false
	for k in ["cargo_id", "bay_rule", "delivered_proof", "receipt_id"]:
		if typeof(d.get(k)) != TYPE_STRING:
			error = "contract field %s is invalid" % k
			return false
	var st: String = d["state"]
	if (st in ["delivered", "settled"]) != (d["delivered_proof"] != ""):
		error = "delivery proof does not match the state"
		return false
	if (st == "settled") != (d["receipt_id"] != ""):
		error = "payment receipt does not match the state"
		return false
	id = sid
	mode = d["mode"]
	state = st
	cargo_id = d["cargo_id"]
	cargo_kg = int(d["cargo_kg"])
	cargo_pos_mm = int(d["cargo_pos_mm"])
	driver_fee_paise = int(d["driver_fee_paise"])
	owner_revenue_paise = int(d["owner_revenue_paise"])
	load_minutes = int(d["load_minutes"])
	unload_minutes = int(d["unload_minutes"])
	bay_rule = d["bay_rule"]
	delivered_proof = d["delivered_proof"]
	receipt_id = d["receipt_id"]
	error = ""
	return true
