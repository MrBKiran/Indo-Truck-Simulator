extends RefCounted
# Append-only ledger. Every entry has a durable event_id. Posting the same event again
# with the same content changes nothing (replayed). The same id with different content is a
# conflict: it is logged and rejected. Balances are derived from the entries, never stored.

const Money = preload("res://core/money.gd")
const POLICY_VERSION := 1

var entries: Array = []          # of Dictionary, append-only
var conflicts: Array = []        # rejected reuses of an event id
var error := ""
var _by_event := {}              # event_id -> index in entries
var _balance := {}               # account -> paise (cache of the entries)

func count() -> int:
	return entries.size()

func has_event(event_id: String) -> bool:
	return _by_event.has(event_id)

func entry_for(event_id: String) -> Dictionary:
	if _by_event.has(event_id):
		return entries[_by_event[event_id]]
	return {}

func balance(account: String) -> int:
	return _balance.get(account, 0)

func net_for_job(job_id: String, account: String) -> int:
	var total := 0
	for e in entries:
		if e["job_id"] == job_id and e["account"] == account:
			total += int(e["amount_paise"])
	return total

func count_prefix(prefix: String) -> int:
	var n := 0
	for e in entries:
		if String(e["event_id"]).begins_with(prefix):
			n += 1
	return n

# Returns {"status": "created" | "replayed" | "conflict" | "invalid", "entry": Dictionary}.
func post(event_id: String, account: String, amount: Variant, job_id: String, reason: String, clock_min: int = 0) -> Dictionary:
	if event_id.is_empty() or account.is_empty() or not Money.is_whole(amount) or int(amount) == 0:
		return {"status": "invalid", "entry": {}}
	var paise := int(amount)
	if _by_event.has(event_id):
		var old: Dictionary = entries[_by_event[event_id]]
		if old["account"] == account and old["amount_paise"] == paise and old["job_id"] == job_id and old["reason"] == reason:
			return {"status": "replayed", "entry": old}
		conflicts.append({"event_id": event_id, "account": account, "amount_paise": paise, "job_id": job_id, "reason": reason})
		return {"status": "conflict", "entry": old}
	var e := {
		"id": "L%06d" % (entries.size() + 1),
		"event_id": event_id,
		"account": account,
		"amount_paise": paise,
		"job_id": job_id,
		"clock": clock_min,
		"reason": reason,
		"policy_version": POLICY_VERSION,
	}
	_by_event[event_id] = entries.size()
	entries.append(e)
	_balance[account] = balance(account) + paise
	return {"status": "created", "entry": e}

func to_dict() -> Dictionary:
	return {"v": 1, "entries": entries.duplicate(true), "conflicts": conflicts.size()}

# Replaces the contents only if the whole dictionary is valid. Sets `error` otherwise.
func from_dict(d: Dictionary) -> bool:
	var raw: Variant = d.get("entries")
	if typeof(raw) != TYPE_ARRAY:
		error = "ledger entries missing"
		return false
	var fresh_entries: Array = []
	var fresh_index := {}
	var fresh_balance := {}
	for i in raw.size():
		var e: Variant = raw[i]
		if typeof(e) != TYPE_DICTIONARY:
			error = "ledger entry %d is not an object" % i
			return false
		for k in ["id", "event_id", "account", "job_id", "reason"]:
			if typeof(e.get(k)) != TYPE_STRING or (k != "reason" and String(e[k]).is_empty()):
				error = "ledger entry %d has a bad %s" % [i, k]
				return false
		for k in ["amount_paise", "clock", "policy_version"]:
			if not Money.is_whole(e.get(k)):
				error = "ledger entry %d has a bad %s" % [i, k]
				return false
		var paise := int(e["amount_paise"])
		if paise == 0 or e["id"] != "L%06d" % (i + 1):
			error = "ledger entry %d is out of sequence or empty" % i
			return false
		if fresh_index.has(e["event_id"]):
			error = "duplicate event id " + String(e["event_id"])
			return false
		fresh_index[e["event_id"]] = i
		fresh_balance[e["account"]] = int(fresh_balance.get(e["account"], 0)) + paise
		fresh_entries.append({
			"id": e["id"], "event_id": e["event_id"], "account": e["account"],
			"amount_paise": paise, "job_id": e["job_id"], "clock": int(e["clock"]),
			"reason": e["reason"], "policy_version": int(e["policy_version"]),
		})
	entries = fresh_entries
	_by_event = fresh_index
	_balance = fresh_balance
	conflicts = []
	error = ""
	return true
