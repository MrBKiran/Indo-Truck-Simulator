extends RefCounted
# The player's own transport business: trucks bought outright or on a simulated loan, their wear and service, parking
# space for more of them, and hired drivers who earn while the player drives. Money only moves through the ledger, and
# every payment has an id that says what it is for ("loan/L1/007", "crew/D1/051"), so nothing can be charged or paid
# twice, whatever is retried or reloaded. Fictional prices and terms. Caller: core/road_run.gd; screen: core/office.gd.

const Money = preload("res://core/money.gd")
const Ledger = preload("res://core/ledger.gd")
const Spec = preload("res://core/vehicle_spec.gd")

const JOB := "COMPANY"

var cfg := {}
var trucks: Array = []        # {"id", "model", "fuel_l", "odo_m", "damage", "tyre", "brake", "engine", "driver"}; wear 0 new, 1 worn out
var loans: Array = []         # {"id", "truck", "principal", "charge", "days", "paid"}
var crew: Array = []          # {"id", "name", "truck", "days"}
var active := ""              # the truck the player drives as an owner
var garage_level := 0
var truck_seq := 0
var loan_seq := 0
var crew_seq := 0
var money_seq := 0            # services, repairs, sales and garage payments
var last_day := 1             # business days up to this one are booked
var error := ""

func setup(c: Dictionary) -> void:
	cfg = c

func n(key: String) -> int:
	return int(cfg.get(key, 0))

func slots() -> int:
	return n("garage_slots") + garage_level * n("garage_step")

func truck(id: String) -> Dictionary:
	for t: Dictionary in trucks:
		if t["id"] == id:
			return t
	return {}

func loan_of(truck_id: String) -> Dictionary:
	for l: Dictionary in loans:
		if l["truck"] == truck_id and int(l["paid"]) < int(l["days"]):
			return l
	return {}

# ---------------------------------------------------------------- buying and selling
static func instalment(l: Dictionary, i: int) -> int:                          # the parts always add up to the whole, to the paisa
	var total := int(l["principal"]) + int(l["charge"])
	var d := int(l["days"])
	@warning_ignore("integer_division")
	return total * i / d - total * (i - 1) / d

func outstanding(l: Dictionary) -> int:                                        # settling early drops the charge for the days not used
	@warning_ignore("integer_division")
	return int(l["principal"]) - int(l["principal"]) * int(l["paid"]) / int(l["days"])

func quote(spec: Spec) -> Dictionary:
	var dep := Money.round_div(spec.price_paise * n("deposit_percent"), 100)
	var l := {"principal": spec.price_paise - dep, "charge": Money.round_div((spec.price_paise - dep) * n("loan_charge_percent"), 100), "days": n("loan_days"), "paid": 0}
	return {"price": spec.price_paise, "deposit": dep, "loan": l, "daily": instalment(l, 1)}

# Money for the business comes from its own account first, then from the driver's savings (moved by a matched pair).
func funds(ledger: Ledger) -> int:
	return ledger.balance("owner") + maxi(ledger.balance("driver"), 0)

func _cover(amount: int, ledger: Ledger, clock: int) -> bool:
	var gap := amount - ledger.balance("owner")
	if gap <= 0:
		return true
	if gap > ledger.balance("driver"):
		return false
	money_seq += 1
	ledger.post("invest/%03d/driver" % money_seq, "driver", -gap, JOB, "savings put into the business", clock)
	ledger.post("invest/%03d/owner" % money_seq, "owner", gap, JOB, "savings put into the business", clock)
	return true

func _r(ok: bool, code: String, text: String) -> Dictionary:
	return {"ok": ok, "code": code, "text": text}

func buy(spec: Spec, on_loan: bool, ledger: Ledger, clock: int) -> Dictionary:
	if trucks.size() >= slots():
		return _r(false, "no_space", "No parking space for another truck    /    rent more space first")
	var q := quote(spec)
	var pay: int = q["deposit"] if on_loan else q["price"]
	if not _cover(pay, ledger, clock):
		return _r(false, "no_money", "You need %s, you have %s" % [Money.to_text(pay), Money.to_text(funds(ledger))])
	truck_seq += 1
	var id := "T%02d" % truck_seq
	ledger.post("buy/%s" % id, "owner", -pay, JOB, ("deposit for " if on_loan else "bought ") + spec.display_name, clock)
	trucks.append({"id": id, "model": spec.id, "fuel_l": spec.start_l, "odo_m": 0.0, "damage": 0.0, "tyre": 0.0, "brake": 0.0, "engine": 0.0, "driver": ""})
	if on_loan:
		loan_seq += 1
		var l: Dictionary = q["loan"]
		l["id"] = "L%d" % loan_seq
		l["truck"] = id
		loans.append(l)
	if active == "":
		active = id
	return _r(true, "bought", "%s is yours    /    %s paid%s" % [spec.display_name, Money.to_text(pay), "    /    %s a day" % Money.to_text(q["daily"]) if on_loan else ""])

func value(t: Dictionary, spec: Spec) -> int:
	var worn := (float(t["tyre"]) * 0.05 + float(t["brake"]) * 0.03 + float(t["engine"]) * 0.10 + float(t["damage"]) * 0.20 + minf(float(t["odo_m"]) / 4.0e8, 0.35))
	return Money.round_div(Money.round_div(spec.price_paise * n("used_percent"), 100) * roundi((1.0 - worn) * 1000.0), 1000)

func sell(id: String, spec: Spec, ledger: Ledger, clock: int) -> Dictionary:
	var t := truck(id)
	if t.is_empty():
		return _r(false, "unknown", "No such truck")
	if String(t["driver"]) != "":
		return _r(false, "has_driver", "Take the driver off this truck first")
	var l := loan_of(id)
	var owed := 0 if l.is_empty() else outstanding(l)
	var v := value(t, spec)
	if v - owed + ledger.balance("owner") < 0:
		return _r(false, "owes", "The sale brings %s but %s is still owed on it" % [Money.to_text(v), Money.to_text(owed)])
	ledger.post("sell/%s" % id, "owner", v, JOB, "sold " + spec.display_name, clock)
	if owed > 0:
		ledger.post("loan/%s/settled" % l["id"], "owner", -owed, JOB, "loan settled early", clock)
	if not l.is_empty():
		loans.erase(l)
	trucks.erase(t)
	if active == id:
		active = String(trucks[0]["id"]) if not trucks.is_empty() else ""
		if active != "" and String(truck(active)["driver"]) != "":
			active = ""
			for o: Dictionary in trucks:
				if String(o["driver"]) == "":
					active = String(o["id"])
	return _r(true, "sold", "Sold for %s%s" % [Money.to_text(v), "    /    %s went to the lender" % Money.to_text(owed) if owed > 0 else ""])

# ---------------------------------------------------------------- wear and service
# km: represented kilometres since the last call; load 0..1 of the payload; braking 0..1.
func wear(t: Dictionary, km: float, load: float, braking: float) -> void:
	t["tyre"] = minf(float(t["tyre"]) + km / n("tyre_km") * (0.75 + 0.5 * load), 1.0)
	t["brake"] = minf(float(t["brake"]) + km / n("brake_km") * (0.4 + 0.6 * load + 4.0 * braking), 1.0)
	t["engine"] = minf(float(t["engine"]) + km / n("engine_km") * (0.8 + 0.4 * load), 1.0)

# What wear does to the truck: up to 18 % less grip, 40 % less brake and 20 % more diesel. New parts only bring it back to
# normal; nothing the player buys makes a truck better than its specification.
static func effects(t: Dictionary) -> Dictionary:
	return {"grip": 1.0 - 0.18 * float(t["tyre"]), "brake": 1.0 - 0.40 * float(t["brake"]), "burn": 1.0 + 0.20 * float(t["engine"])}

func service_cost(t: Dictionary, spec: Spec) -> int:
	var p := spec.price_paise
	var c := 0
	for pair: Array in [["tyre", "tyre_cost_permille"], ["brake", "brake_cost_permille"], ["engine", "engine_cost_permille"], ["damage", "repair_permille"]]:
		c += Money.round_div(p * n(pair[1]) * roundi(float(t[pair[0]]) * 1000.0), 1000000)
	return Money.round_div(c, 100) * 100

func service(id: String, spec: Spec, ledger: Ledger, clock: int) -> Dictionary:
	var t := truck(id)
	if t.is_empty():
		return _r(false, "unknown", "No such truck")
	var c := service_cost(t, spec)
	if c < 5000:
		return _r(false, "no_need", "This truck needs no work yet")
	if not _cover(c, ledger, clock):
		return _r(false, "no_money", "The work costs %s, you have %s" % [Money.to_text(c), Money.to_text(funds(ledger))])
	money_seq += 1
	ledger.post("service/%03d/%s" % [money_seq, id], "owner", -c, JOB, "service and repairs, " + spec.display_name, clock)
	for k: String in ["tyre", "brake", "engine", "damage"]:
		t[k] = 0.0
	return _r(true, "serviced", "Serviced and repaired    /    %s" % Money.to_text(c))

# ---------------------------------------------------------------- space and people
func buy_garage(ledger: Ledger, clock: int) -> Dictionary:
	if garage_level >= n("garage_max_level"):
		return _r(false, "max", "The garage cannot grow any further")
	var c := n("garage_price_paise")
	if not _cover(c, ledger, clock):
		return _r(false, "no_money", "The garage costs %s, you have %s" % [Money.to_text(c), Money.to_text(funds(ledger))])
	garage_level += 1
	ledger.post("garage/%d" % garage_level, "owner", -c, JOB, "garage space", clock)
	return _r(true, "garage", "Room for %d trucks now" % slots())

func free_truck() -> String:
	for t: Dictionary in trucks:
		if String(t["driver"]) == "" and String(t["id"]) != active:
			return String(t["id"])
	return ""

func hire(ledger: Ledger, clock: int) -> Dictionary:
	var id := free_truck()
	if id == "":
		return _r(false, "no_truck", "A driver needs a truck of yours that you are not driving")
	var c := n("crew_joining_paise")
	if not _cover(c, ledger, clock):
		return _r(false, "no_money", "Hiring costs %s, you have %s" % [Money.to_text(c), Money.to_text(funds(ledger))])
	crew_seq += 1
	var names: Array = cfg["crew_names"]
	var d := {"id": "D%d" % crew_seq, "name": String(names[(crew_seq - 1) % names.size()]), "truck": id, "days": 0}
	ledger.post("hire/%s" % d["id"], "owner", -c, JOB, "hired %s" % d["name"], clock)
	crew.append(d)
	truck(id)["driver"] = d["id"]
	return _r(true, "hired", "%s now drives %s for you" % [d["name"], id])

func dismiss(crew_id: String) -> Dictionary:
	for d: Dictionary in crew:
		if d["id"] == crew_id:
			truck(d["truck"])["driver"] = ""
			crew.erase(d)
			return _r(true, "left", "%s has left the company" % d["name"])
	return _r(false, "unknown", "No such driver")

# ---------------------------------------------------------------- the daily books
# Books every business day after last_day up to `day`: loan instalments, then what each hired driver brought in.
func run_days(day: int, ledger: Ledger, specs: Callable) -> Array:
	var out: Array = []
	while last_day < day:
		last_day += 1
		var clock := (last_day - 1) * 1440
		var net := 0
		for l: Dictionary in loans:
			if int(l["paid"]) < int(l["days"]):
				var i := int(l["paid"]) + 1
				var amount := instalment(l, i)
				if ledger.post("loan/%s/%03d" % [l["id"], i], "owner", -amount, JOB, "loan instalment", clock)["status"] == "created":
					l["paid"] = i
					net -= amount
		for d: Dictionary in crew:
			var t := truck(d["truck"])
			var spec: Spec = specs.call(String(t["model"]))
			d["days"] = int(d["days"]) + 1
			ledger.post("wage/%s/%04d" % [d["id"], last_day], "owner", -n("crew_wage_paise"), JOB, "wage of %s" % d["name"], clock)
			net -= n("crew_wage_paise")
			var earned := crew_day(d, t, spec, last_day)
			if earned > 0:
				ledger.post("crew/%s/%04d" % [d["id"], last_day], "owner", earned, JOB, "work done by %s" % d["name"], clock)
				net += earned
				t["odo_m"] = float(t["odo_m"]) + n("crew_km") * 1000.0
				wear(t, float(n("crew_km")), 0.6, 0.02)
		if net != 0:
			out.append({"kind": "company_day", "day": last_day, "net_paise": net})
	return out

# One day of a hired driver, always the same for the same driver and day. A truck in poor condition stays in the yard.
func crew_day(d: Dictionary, t: Dictionary, spec: Spec, day: int) -> int:
	if maxf(maxf(float(t["tyre"]), float(t["brake"])), float(t["engine"])) >= 0.95 or float(t["damage"]) >= 0.8:
		return 0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s|%s|%d" % [d["id"], t["id"], day])
	if rng.randi() % 100 < n("crew_idle_percent"):
		return 0
	var pct := 75 + rng.randi() % 50
	return Money.round_div(spec.crew_day_paise * pct, 100000) * 1000

# The company closes until `day`: no instalments, wages or income for those days.
func close_until(day: int) -> void:
	last_day = maxi(last_day, day)

# ---------------------------------------------------------------- saving
func to_dict() -> Dictionary:
	return {"trucks": trucks.duplicate(true), "loans": loans.duplicate(true), "crew": crew.duplicate(true), "active": active, "garage_level": garage_level,
		"truck_seq": truck_seq, "loan_seq": loan_seq, "crew_seq": crew_seq, "money_seq": money_seq, "last_day": last_day}

func _bad(why: String) -> bool:
	error = why
	return false

# Takes the saved company only if all of it is consistent with itself and with the ledger; otherwise changes nothing.
func from_dict(d: Dictionary, ledger: Ledger, models: Array) -> bool:
	for k: String in ["garage_level", "truck_seq", "loan_seq", "crew_seq", "money_seq", "last_day"]:
		if not Money.is_whole(d.get(k)) or int(d[k]) < 0:
			return _bad("company field %s is invalid" % k)
	for k: String in ["trucks", "loans", "crew"]:
		if typeof(d.get(k)) != TYPE_ARRAY:
			return _bad("company %s are missing" % k)
	var seen := {}
	for t: Variant in d["trucks"]:
		if typeof(t) != TYPE_DICTIONARY or typeof(t.get("id")) != TYPE_STRING or seen.has(t["id"]) or not t.get("model") in models or typeof(t.get("driver")) != TYPE_STRING:
			return _bad("a truck record is invalid")
		for k: String in ["fuel_l", "odo_m", "damage", "tyre", "brake", "engine"]:
			if typeof(t.get(k)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(t[k]) or t[k] < 0.0 or (k in ["damage", "tyre", "brake", "engine"] and t[k] > 1.0):
				return _bad("truck %s has a bad %s" % [t["id"], k])
		if not ledger.has_event("buy/" + String(t["id"])) or ledger.has_event("sell/" + String(t["id"])):
			return _bad("truck %s was never paid for" % t["id"])
		seen[t["id"]] = String(t["driver"])
	if typeof(d.get("active")) != TYPE_STRING or (d["active"] != "" and not seen.has(d["active"])):
		return _bad("the truck in use is not owned")
	for l: Variant in d["loans"]:
		if typeof(l) != TYPE_DICTIONARY or typeof(l.get("id")) != TYPE_STRING or not seen.has(l.get("truck")):
			return _bad("a loan record is invalid")
		for k: String in ["principal", "charge", "days", "paid"]:
			if not Money.is_whole(l.get(k)) or int(l[k]) < 0:
				return _bad("loan %s has a bad %s" % [l["id"], k])
		if int(l["days"]) < 1 or ledger.count_prefix("loan/%s/" % l["id"]) != int(l["paid"]):
			return _bad("loan %s does not match its receipts" % l["id"])
	var with_driver := 0
	for c: Variant in d["crew"]:
		if typeof(c) != TYPE_DICTIONARY or typeof(c.get("id")) != TYPE_STRING or typeof(c.get("name")) != TYPE_STRING or not Money.is_whole(c.get("days")) or seen.get(c.get("truck"), "") != c["id"]:
			return _bad("a driver record is invalid")
		with_driver += 1
	for id: String in seen:
		with_driver -= 1 if seen[id] != "" else 0
	if with_driver != 0 or (d["active"] != "" and seen[d["active"]] != ""):
		return _bad("drivers and trucks do not match")
	if int(d["garage_level"]) != ledger.count_prefix("garage/") or (d["trucks"] as Array).size() > n("garage_slots") + int(d["garage_level"]) * n("garage_step"):
		return _bad("garage space does not match its receipts")
	trucks = (d["trucks"] as Array).duplicate(true)
	loans = (d["loans"] as Array).duplicate(true)
	crew = (d["crew"] as Array).duplicate(true)
	active = d["active"]
	for k: String in ["garage_level", "truck_seq", "loan_seq", "crew_seq", "money_seq", "last_day"]:
		set(k, int(d[k]))
	error = ""
	return true
