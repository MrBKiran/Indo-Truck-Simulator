extends SceneTree
# Phase 4 tests: the 30 km map with its six depots, the truck fleet, the job market, the player's own company, version 2
# saves and the move from the short map, wear, traffic round the player, the seasons, and one whole delivery driven by
# the autopilot. Headless:
#   Godot_v4.8-stable_win64_console.exe --headless --path <project> --script res://tests_phase4.gd

const RoadMap = preload("res://core/road_map.gd")
const RoadRun = preload("res://core/road_run.gd")
const RoadGround = preload("res://core/road_ground.gd")
const Autodrive = preload("res://core/autodrive.gd")
const Vehicle = preload("res://core/vehicle.gd")
const Spec = preload("res://core/vehicle_spec.gd")
const Collision = preload("res://core/collision.gd")
const Traffic = preload("res://core/traffic.gd")
const Axle = preload("res://core/axle.gd")
const Ledger = preload("res://core/ledger.gd")
const Company = preload("res://core/company.gd")
const Market = preload("res://core/market.gd")
const Office = preload("res://core/office.gd")
const Season = preload("res://core/season.gd")
const Look = preload("res://core/look.gd")
const Plants = preload("res://core/plants.gd")
const Gps = preload("res://core/gps.gd")
const Weather = preload("res://core/weather.gd")
const Controls = preload("res://core/controls.gd")

const DT := 1.0 / 60.0
const DEPOTS := ["A", "B", "C", "D", "E", "F"]

var failures := 0
var checks := 0
var map: RoadMap
var spec: Spec

func check(ok: bool, title: String) -> void:
	checks += 1
	if ok:
		print("PASS ", title)
	else:
		failures += 1
		printerr("FAIL ", title)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	map = RoadMap.new()
	spec = Spec.load_default("rigid_4x2_unbranded")
	if not map.load_map(RoadMap.LONG_DIR):
		check(false, "the 30 km map loads: " + map.error)
	else:
		test_map()
		test_fleet()
		test_market()
		test_employee()
		test_owner()
		test_company_days()
		test_wear()
		test_saves()
		test_pilot_move()
		test_traffic()
		test_seasons()
		test_drive()
		await test_scene()
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func new_run() -> RoadRun:
	var r := RoadRun.new()
	if not r.setup(map, spec):
		printerr("setup errors: ", r.errors)
	return r

func park(r: RoadRun, v: Vehicle, id: String) -> void:
	var b: Dictionary = r.sites[id]["bay"]
	var f: Vector2 = b["f"]
	v.pos = b["c"]
	v.yaw = atan2(-f.x, -f.y)
	v.speed = 0.0
	v.parked = true
	r.park_timer = 9.0

func give(r: RoadRun, account: String, paise: int, tag := "gift") -> void:
	r.ledger.post("test/" + tag, account, paise, "TEST", "test money", 0)

func pick(r: RoadRun, test: Callable) -> bool:
	var list := r.offers_here()
	for i in list.size():
		if test.call(list[i]):
			return r.pick_offer(i)
	return false

func test_map() -> void:
	var r := new_run()
	check(r.errors.is_empty() and r.market != null and r.company != null, "MAP 01 the 30 km job file fits the compiled map %s" % str(r.errors))
	var bad: Array = []
	var far := 0.0
	for a: String in DEPOTS:
		for b: String in DEPOTS:
			if a != b:
				var d := r.market.km(a, b)
				far = maxf(far, d)
				if d <= 0.0:
					bad.append(a + b)
	check(bad.is_empty(), "MAP 02 every depot reaches every other one by a legal route (longest %.1f km)" % far)
	var off: Array = []
	for id: String in DEPOTS:
		var s: Dictionary = r.sites[id]
		var c: Vector2 = s["bay"]["c"]
		if not map.on_apron(c) or bool(map.surface(c.x, c.y, float(s["y"]), -1)["road"]):
			off.append(id)
	check(off.is_empty() and map.aprons.size() == 6, "MAP 03 the six bays lie on concrete beside the road, clear of the traffic lane %s" % str(off))
	check(r.gates.size() == 4, "MAP 04 two toll plazas charge in both directions (%d gates)" % r.gates.size())
	var towns := {}
	for id: String in DEPOTS:
		towns[r.cfg["depots"][id]["town"]] = true
	check(towns.size() >= 5, "MAP 05 the depots stand in %d different places" % towns.size())
	var fuel := 0
	for id in r.sites:
		fuel += 1 if String(r.sites[id]["kind"]) == "fuel" else 0
	check(fuel == 2, "MAP 06 there are two fuel stations")

func test_fleet() -> void:
	var ids := Spec.all_ids()
	var bad: Array = []
	var bodies := {}
	for id: String in ids:
		var s: Spec = Spec.load_default(id)
		if not s.errors.is_empty():
			bad.append([id, s.errors])
		bodies[s.body] = true
		if not Axle.check(s, s.payload_kg(), s.cargo_pos_mm)["ok_load"] or Axle.check(s, s.payload_kg() + 300, s.cargo_pos_mm)["ok_load"]:
			bad.append([id, "payload"])
	check(ids.size() == 8 and bad.is_empty(), "FLT 01 all %d trucks are sound and their payload is what the axles allow %s" % [ids.size(), str(bad)])
	check(bodies.size() == 6, "FLT 02 there are six kinds of body %s" % str(bodies.keys()))
	var t := {}
	for id: String in ["light_4x2_open", "heavy_6x2_open"]:
		var v := Vehicle.new(Spec.load_default(id))
		v.cargo_kg = v.spec.payload_kg()
		v.parked = false
		v.speed_limit = 22.0
		var s := 0.0
		while v.speed < 11.0 and s < 90.0:
			v.step(DT, 1.0, 0.0, 0.0)
			s += DT
		t[id] = s
	check(t["heavy_6x2_open"] > t["light_4x2_open"] and t["heavy_6x2_open"] < 89.0, "FLT 03 the loaded heavy truck pulls away more slowly than the light one (%.1f s and %.1f s to 40 km/h)" % [t["heavy_6x2_open"], t["light_4x2_open"]])

func test_market() -> void:
	var r := new_run()
	var m := r.market
	check(str(m.board("A", 3, 5, 2)) == str(m.board("A", 3, 5, 2)) and str(m.board("A", 3, 5, 2)) != str(m.board("A", 4, 5, 2)), "MKT 01 the same day always shows the same board, the next day another")
	var orphans: Array = []
	var no_light: Array = []
	var cats := {}
	var n := 0
	for h: String in DEPOTS:
		for d in range(1, 60):
			var mo := (d * 5) % 12 + 1
			var b := m.board(h, d, d, mo)
			if String(b[b.size() - 1]["job"]) != "" or b.size() < 4:
				orphans.append([h, d, "board"])
			var light := false
			for o: Dictionary in b:
				if String(o["job"]) == "":
					continue
				n += 1
				cats[m.cfg["cargo"][o["cargo"]]["category"]] = true
				light = light or String(o["size"]) == "light"
				var c := m.company_truck(o)
				if c == "" or m.refusal(o, m.spec_of(c)) != "" or String(o["to"]) == h or not m.valid(o):
					orphans.append([h, d, o["cargo"]])
			if not light:
				no_light.append([h, d])
	check(orphans.is_empty(), "MKT 02 each of %d orders has a truck that may carry it, a real destination and a price its own rule confirms %s" % [n, str(orphans.slice(0, 3))])
	check(no_light.size() < 40, "MKT 03 a depot nearly always has work for the smallest truck (%d of 354 boards without)" % no_light.size())
	check(cats.size() >= 11, "MKT 04 the boards carry %d categories of goods" % cats.size())
	var p := func(kg: int, km: float, urgent: bool, mo: int) -> int: return m.freight_paise("onions", kg, km, urgent, mo)
	check(p.call(4000, 10.0, false, 6) < p.call(8000, 10.0, false, 6) and p.call(4000, 10.0, false, 6) < p.call(4000, 20.0, false, 6) and p.call(4000, 10.0, false, 6) < p.call(4000, 10.0, true, 6) and p.call(4000, 10.0, false, 6) < p.call(4000, 10.0, false, 12),
		"MKT 05 weight, distance, urgency and the season each raise the freight")
	var milk := m.offer("x", "milk", "F", "C", 6000, "medium", false, 2)
	check(m.refusal(milk, m.spec_of("rigid_4x2_unbranded")).contains("refrigerated") and m.refusal(milk, m.spec_of("reefer_4x2")) == "", "MKT 06 chilled milk is refused on an open truck, with the reason (%s)" % m.refusal(milk, m.spec_of("rigid_4x2_unbranded")))
	var steel := m.offer("x", "steel", "D", "A", 9000, "medium", false, 2)
	check(m.refusal(steel, m.spec_of("light_4x2_open")).begins_with("Too heavy"), "MKT 07 nine tonnes of steel are refused on the light truck")
	var forged := milk.duplicate(true)
	forged["def"]["driver_fee_paise"] = 99999900
	check(not m.valid(forged), "MKT 08 an order with a forged fee is not accepted")

func test_employee() -> void:
	var r := new_run()
	var v := Vehicle.new(spec)
	check(not r.interact(v), "EMP 01 nothing happens away from a bay")
	park(r, v, "A")
	pick(r, func(o: Dictionary) -> bool: return String(o["job"]) != "" and String(o["size"]) == "light")
	var o := r.offer().duplicate(true)
	check(r.interact(v) and r.spec.id == r.market.company_truck(o) and v.spec == r.spec and v.cargo_kg == int(o["kg"]), "EMP 02 the company hands over the truck that fits the load (%s, %d kg)" % [r.spec.display_name, v.cargo_kg])
	check(not r.toggle_mode(v) and not r.pick_offer(0), "EMP 03 neither the order nor the truck can be changed with a load on board")
	var wrong := "B" if String(o["to"]) != "B" else "C"
	park(r, v, wrong)
	check(not r.interact(v) and String(r.last_result["code"]) == "wrong_depot", "EMP 04 the wrong depot refuses the load (%s)" % r.last_result["text"])
	park(r, v, String(o["to"]))
	var before := r.ledger.balance("driver")
	check(r.interact(v) and v.cargo_kg == 0 and r.home == String(o["to"]), "EMP 05 the right depot takes it, and the next orders come from there")
	var got := r.ledger.balance("driver") - before
	check(got > 0 and got <= int(o["def"]["driver_fee_paise"]), "EMP 06 the driver earned %d paise once" % got)
	var n := r.ledger.entries.size()
	r.contract.settle(r.ledger, 0)
	check(r.ledger.count_prefix("J") >= 1 and r.ledger.entries.size() == n, "EMP 07 nothing is paid a second time")
	# an empty run
	check(pick(r, func(x: Dictionary) -> bool: return String(x["job"]) == ""), "EMP 08 the board also offers an empty run")
	var to := String(r.offer()["to"])
	r.park_timer = 9.0
	check(r.interact(v) and r.returning_empty and r.goal_depot() == to, "EMP 09 the empty run guides the driver to %s" % to)
	park(r, v, to)
	check(r.interact(v) and not r.returning_empty and r.home == to, "EMP 10 arriving empty opens that depot's board")

func test_owner() -> void:
	var r := new_run()
	var v := Vehicle.new(spec)
	park(r, v, "A")
	check(not r.toggle_mode(v) and String(r.last_result["code"]) == "no_truck", "OWN 01 without a truck of one's own there is no owner mode (%s)" % r.last_result["text"])
	var light := r.market.spec_of("light_4x2_open")
	check(String(r.company.buy(light, true, r.ledger, 0)["code"]) == "no_money" and r.company.trucks.is_empty(), "OWN 02 a truck cannot be had without the deposit")
	var dep: int = r.company.quote(light)["deposit"]
	var fees := 0
	for d in range(1, 9):
		fees += int(r.market.board("A", d, d, 2)[0]["def"]["driver_fee_paise"])
	check(dep * 8 < fees * 10 and dep > fees / 8 * 3, "OWN 03 the first deposit (%d) takes several jobs to save, not dozens (eight pay about %d)" % [dep / 100, fees / 100])
	give(r, "driver", dep + 500000)
	check(r.company.buy(light, true, r.ledger, 0)["ok"] and r.ledger.balance("driver") == 500000 and r.ledger.balance("owner") == 0, "OWN 04 savings pay the deposit, moved into the business to the paisa")
	check(String(r.company.buy(light, true, r.ledger, 0)["code"]) == "no_space", "OWN 05 a second truck needs parking space")
	check(r.toggle_mode(v) and r.mode == "owner" and v.spec.id == "light_4x2_open", "OWN 06 M puts the driver into the own truck")
	check(pick(r, func(o: Dictionary) -> bool: return String(o["job"]) != "" and r.market.refusal(o, r.spec) != ""), "OWN 07 there is an order this truck cannot take")
	check(not r.interact(v) and String(r.last_result["code"]) == "truck_mismatch" and v.cargo_kg == 0, "OWN 08 and it is refused with the reason (%s)" % r.last_result["text"])
	pick(r, func(o: Dictionary) -> bool: return String(o["job"]) != "" and r.market.refusal(o, r.spec) == "")
	var o := r.offer().duplicate(true)
	r.interact(v)
	var b0 := r.ledger.balance("owner")
	for g: Dictionary in r.gates:
		if g["id"] == "P1N":
			r._check_gates(g["origin"] - g["dir"] * 2.0, g["origin"] + g["dir"] * 2.0)
			r._check_gates(g["origin"] - g["dir"] * 2.0, g["origin"] + g["dir"] * 2.0)
			check(b0 - r.ledger.balance("owner") == r.toll_fee(g) and r.toll_fee(g) < int(g["fee_paise"]), "OWN 09 the owner pays the toll once, and a light truck pays less (%d paise)" % r.toll_fee(g))
	var b1 := r.ledger.balance("owner")
	park(r, v, String(o["to"]))
	r.interact(v)
	check(r.ledger.balance("owner") - b1 == int(o["def"]["owner_revenue_paise"]) and r.ledger.balance("driver") == 500000, "OWN 10 the whole freight goes to the business (%d paise)" % (r.ledger.balance("owner") - b1))
	var f0 := v.fuel_l
	v.fuel_l = 20.0
	park(r, v, "FUEL1")
	var b2 := r.ledger.balance("owner")
	check(r.interact(v) and r.ledger.balance("owner") < b2 and v.fuel_l > f0 - 1.0, "OWN 11 diesel is paid by the business")
	park(r, v, r.home)
	check(r.toggle_mode(v) and v.spec.id != "" and r.company.truck("T01")["fuel_l"] > 20.0, "OWN 12 back to employment: the own truck keeps its tank and waits")

func test_company_days() -> void:
	var r := new_run()
	var c := r.company
	give(r, "owner", 500000000)
	var light := r.market.spec_of("light_4x2_open")
	c.buy(light, true, r.ledger, 0)
	var l: Dictionary = c.loans[0].duplicate()
	var total := 0
	for i in range(1, int(l["days"]) + 1):
		total += Company.instalment(l, i)
	check(total == int(l["principal"]) + int(l["charge"]), "CMP 01 the instalments add up to the loan and its charge exactly")
	c.run_days(4, r.ledger, r.market.spec_of)
	var n := r.ledger.entries.size()
	c.run_days(4, r.ledger, r.market.spec_of)
	check(r.ledger.count_prefix("loan/L1/") == 3 and r.ledger.entries.size() == n, "CMP 02 three days are three instalments, however often the books are run")
	check(not c.hire(r.ledger, 0)["ok"], "CMP 03 no driver is hired without a truck to spare")
	check(c.buy_garage(r.ledger, 0)["ok"] and c.slots() == 4 and c.buy(r.market.spec_of("heavy_6x2_open"), false, r.ledger, 0)["ok"], "CMP 04 a bigger garage makes room for a heavy truck")
	check(c.hire(r.ledger, 0)["ok"] and c.truck("T02")["driver"] == "D1", "CMP 05 a hired driver takes the second truck")
	check(not r.use_truck(Vehicle.new(spec), "T02"), "CMP 06 the player cannot take the truck from under its driver")
	var b0 := r.ledger.balance("owner")
	c.run_days(34, r.ledger, r.market.spec_of)
	var made := r.ledger.balance("owner") - b0
	check(r.ledger.count_prefix("wage/D1/") == 30 and r.ledger.count_prefix("crew/D1/") < 30 and r.ledger.count_prefix("crew/D1/") > 15, "CMP 07 thirty days: thirty wages, and work on %d of them" % r.ledger.count_prefix("crew/D1/"))
	var heavy := r.market.spec_of("heavy_6x2_open")
	check(made > 0 and made < heavy.price_paise / 5, "CMP 08 the driver earns more than the loan and wage cost, without paying the truck back in a month (%d rupees)" % (made / 100))
	check(float(c.truck("T02")["tyre"]) > 0.3, "CMP 09 the hired driver's truck wears (tyres %.0f %%)" % (100.0 * float(c.truck("T02")["tyre"])))
	c.truck("T02")["brake"] = 1.0
	check(c.crew_day(c.crew[0], c.truck("T02"), heavy, 50) == 0, "CMP 10 a worn-out truck earns nothing until it is serviced")
	check(c.service("T02", heavy, r.ledger, 0)["ok"] and float(c.truck("T02")["brake"]) == 0.0 and not c.service("T02", heavy, r.ledger, 0)["ok"], "CMP 11 a service makes it sound again and is not sold twice")
	check(not c.sell("T02", heavy, r.ledger, 0)["ok"] and c.dismiss("D1")["ok"] and c.sell("T02", heavy, r.ledger, 0)["ok"], "CMP 12 a truck is sold only without its driver")
	var owed := c.outstanding(c.loans[0])
	var b1 := r.ledger.balance("owner")
	var v1 := c.value(c.truck("T01"), light)
	check(c.sell("T01", light, r.ledger, 0)["ok"] and r.ledger.balance("owner") == b1 + v1 - owed and c.loans.is_empty() and v1 < light.price_paise, "CMP 13 selling a truck settles its loan (%d less %d rupees)" % [v1 / 100, owed / 100])
	# leave: another month without bills
	var r2 := new_run()
	var v := Vehicle.new(spec)
	give(r2, "owner", 500000000)
	r2.company.buy(light, true, r2.ledger, 0)
	park(r2, v, "A")
	check(r2.month() == 2 and r2.leave(v) and r2.month() == 3 and r2.day_of_year(r2.day()) == 60, "CMP 14 leave ends on the first day of the next month")
	r2.company.run_days(r2.day(), r2.ledger, r2.market.spec_of)
	check(r2.ledger.count_prefix("loan/") == 0, "CMP 15 and no instalment fell due meanwhile")
	var rows := 0
	for p in Office.PAGES.size():
		for row: Dictionary in Office.rows(r2, p):
			rows += 1
			if String(row["text"]) == "":
				rows = -999
	check(rows > 25, "CMP 16 the five office pages have %d rows" % rows)
	check(Office.choose(r2, v, {"act": "order", "arg": 1}) and r2.offer_i == 1 and Office.choose(r2, v, {"act": "garage", "arg": ""}), "CMP 17 choosing a row carries it out")

func test_wear() -> void:
	var t := {"tyre": 0.0, "brake": 0.0, "engine": 0.0, "damage": 0.0}
	check(str(Company.effects(t)) == str({"grip": 1.0, "brake": 1.0, "burn": 1.0}), "WEAR 01 a new truck drives exactly to its specification")
	for k: String in ["tyre", "brake", "engine"]:
		t[k] = 1.0
	var e := Company.effects(t)
	check(e["grip"] < 1.0 and e["grip"] > 0.7 and e["brake"] < 0.7 and e["burn"] > 1.1, "WEAR 02 a worn one grips less, brakes less and burns more %s" % str(e))
	var dist := {}
	for worn in [false, true]:
		var v := Vehicle.new(spec)
		v.cargo_kg = 9000
		v.parked = false
		v.speed = 16.0
		if worn:
			v.brake_k = e["brake"]
			v.mu = spec.mu_dry * float(e["grip"])
		var p0 := v.pos
		var guard := 0
		while v.speed > 0.05 and guard < 3000:
			v.step(DT, 0.0, 1.0, 0.0)
			guard += 1
		dist[worn] = p0.distance_to(v.pos)
	check(dist[true] > dist[false] * 1.1, "WEAR 03 worn brakes need %.0f m instead of %.0f m from 58 km/h, loaded" % [dist[true], dist[false]])

func test_saves() -> void:
	var r := new_run()
	var v := Vehicle.new(spec)
	give(r, "owner", 900000000)
	r.company.buy(r.market.spec_of("light_4x2_open"), true, r.ledger, 0)
	r.company.buy_garage(r.ledger, 0)
	r.company.buy(r.market.spec_of("heavy_6x4_tipper"), false, r.ledger, 0)
	r.company.hire(r.ledger, 0)
	park(r, v, "A")
	r.toggle_mode(v)
	pick(r, func(o: Dictionary) -> bool: return String(o["job"]) != "" and r.market.refusal(o, r.spec) == "")
	r.interact(v)
	v.fuel_l = 33.25
	var d: Dictionary = JSON.parse_string(JSON.stringify(r.save_dict(v)))
	var r2 := new_run()
	var v2 := Vehicle.new(spec)
	check(r2.restore(d, v2), "SAV 01 a run with a load, two trucks, a loan and a driver is restored %s" % r2.restore_error)
	check(v2.spec.id == "light_4x2_open" and v2.cargo_kg == v.cargo_kg and v2.fuel_l == 33.25 and r2.mode == "owner" and r2.goal_depot() == r.goal_depot(), "SAV 02 in the same truck, with the same load and goal")
	var was: Dictionary = JSON.parse_string(JSON.stringify(r.company.to_dict()))      # both through JSON, so 1 and 1.0 compare equal
	var now: Dictionary = JSON.parse_string(JSON.stringify(r2.company.to_dict()))
	var differs: Array = []
	for k: String in was:
		if str(was[k]) != str(now.get(k)):
			differs.append(k)
	check(differs.is_empty() and was.size() == now.size(), "SAV 03 with exactly the same company %s" % str(differs))
	park(r2, v2, r2.goal_depot())
	var b := r2.ledger.balance("owner")
	check(r2.interact(v2) and r2.ledger.balance("owner") - b == int(d["active"]["def"]["owner_revenue_paise"]), "SAV 04 and the restored load is delivered and paid")
	var tricks := {"version": func(x: Dictionary) -> void: x["run_v"] = 99,
		"truck": func(x: Dictionary) -> void: x["truck"] = "heavy_6x2_open",
		"unknown truck": func(x: Dictionary) -> void: x["truck"] = "rocket",
		"fee": func(x: Dictionary) -> void: x["active"]["def"]["owner_revenue_paise"] = 99999900,
		"unpaid truck": func(x: Dictionary) -> void: x["company"]["trucks"].append({"id": "T09", "model": "heavy_6x2_open", "fuel_l": 9.0, "odo_m": 0.0, "damage": 0.0, "tyre": 0.0, "brake": 0.0, "engine": 0.0, "driver": ""}),
		"loan": func(x: Dictionary) -> void: x["company"]["loans"][0]["paid"] = 200,
		"garage": func(x: Dictionary) -> void: x["company"]["garage_level"] = 2,
		"driver": func(x: Dictionary) -> void: x["company"]["trucks"][1]["driver"] = "",
		"no company": func(x: Dictionary) -> void: x.erase("company")}
	var passed: Array = []
	for name: String in tricks:
		var x := d.duplicate(true)
		tricks[name].call(x)
		var r3 := new_run()
		var v3 := Vehicle.new(spec)
		if r3.restore(x, v3) or v3.cargo_kg != 0 or r3.ledger.entries.size() != 0:
			passed.append(name)
	check(passed.is_empty(), "SAV 05 %d kinds of damaged or forged saves are refused and change nothing %s" % [tricks.size(), str(passed)])

func test_pilot_move() -> void:
	var pm := RoadMap.new()
	pm.load_map(RoadMap.DIR)
	var old := RoadRun.new()
	old.setup(pm, spec)
	var v := Vehicle.new(spec)
	give(old, "driver", 1234500)
	park(old, v, "A")
	old.interact(v)
	v.odo_m = 98765.0
	old.clock.advance_action("rest/x", 3000.0)
	var d: Dictionary = JSON.parse_string(JSON.stringify(old.save_dict(v)))
	check(d["run_v"] == 1.0, "MOV 01 the short map still writes its own save version")
	var r := new_run()
	var v2 := Vehicle.new(spec)
	check(r.restore(d, v2) and r.migrated, "MOV 02 a run from the short map is taken over %s" % r.restore_error)
	check(r.ledger.balance("driver") == 1234500 and absf(r.clock.minutes - old.clock.minutes) < 0.01 and v2.odo_m == 98765.0 and v2.cargo_kg == 0 and r.idle(), "MOV 03 with its money, clock and odometer; the unfinished load went back")
	r.company.run_days(r.day(), r.ledger, r.market.spec_of)
	var r2 := new_run()
	check(r2.restore(JSON.parse_string(JSON.stringify(r.save_dict(v2))), Vehicle.new(spec)) and not r2.migrated, "MOV 04 and is saved as a long-map run from then on %s" % r2.restore_error)

# [collision boxes with no vehicle at that place, all boxes]. A box may trail its vehicle by one traffic tick.
func ghost_boxes(t: Traffic, world: Collision) -> Array:
	var bad := 0
	for b: Dictionary in world.boxes:
		var ok := false
		for v: Dictionary in t.vehicles:
			if v["box"] == b["id"] and v["alive"]:
				var cp := t._chain_point(t.chains[int(v["chain"])], float(v["s"]), float(v["lat"]), int(v["seg"]))
				ok = Vector2(cp["p"].x, cp["p"].z).distance_to(Vector2(b["cx"], b["cz"])) < 3.0
		bad += 0 if ok else 1
	return [bad, world.boxes.size()]

func test_traffic() -> void:
	var r := new_run()
	var t := Traffic.new()
	check(t.setup(map, 5, "medium", r.cfg["traffic"]), "TRF 01 traffic runs on the 30 km map %s" % t.error)
	var pl := {"pos": Vector2.ZERO, "yaw": 0.0, "speed": 16.0, "hw": 1.25, "hl": 4.5}
	var worst := 0
	var least := 999
	var out := 0
	var clash := 0
	var ghosts := 0
	var boxed := 0
	var world := Collision.new()
	t.attach_world(world)
	var popped := 0
	var seen := {}
	for i in 60 * 60:                                                          # the player drives along the northbound road at 58 km/h
		var cp := t._chain_point(t.chains[0], 9000.0 + 16.0 * i * DT, 0.0, int(t.chains[0]["hint"]))
		pl["pos"] = Vector2(cp["p"].x, cp["p"].z)
		pl["yaw"] = atan2(-(cp["t"] as Vector2).x, -(cp["t"] as Vector2).y)
		t.step(DT, pl)
		if i % 30 == 0 and i > 60:
			worst = maxi(worst, t.count_alive())
			least = mini(least, t.count_alive())
			var g := ghost_boxes(t, world)
			ghosts += g[0]
			boxed += g[1]
			for a: Dictionary in t.vehicles:
				if not a["alive"]:
					continue
				var d := (a["at"] as Vector2).distance_to(pl["pos"])
				out += 1 if d > t.window_m * 1.1 else 0
				if not seen.has("%d|%s|%.3f" % [a["id"], a["kind"], a["vdes"]]):
					seen["%d|%s|%.3f" % [a["id"], a["kind"], a["vdes"]]] = true
					popped += 1 if i > 120 and d < 300.0 else 0
				for b: Dictionary in t.vehicles:
					if b["alive"] and b["id"] > a["id"] and b["chain"] == a["chain"] and absf(a["lat"] - b["lat"]) < (a["wid"] + b["wid"]) * 0.45 and absf(a["s"] - b["s"]) < (a["len"] + b["len"]) * 0.45:
						clash += 1
	check(least >= 14 and worst <= 60 and out == 0, "TRF 02 a minute of driving keeps %d to %d vehicles, all near the player" % [least, worst])
	check(ghosts == 0 and boxed > 0, "TRF 06 every collision box on the road belongs to a vehicle that is there (%d of %d did not)" % [ghosts, boxed])
	check(clash == 0 and popped == 0, "TRF 03 none overlap and none appear in view (%d, %d)" % [clash, popped])
	var town := -1
	for i in t.chains.size():
		if t.chains[i].has("town") and town < 0:
			town = i
	var cp := t._chain_point(t.chains[town], 2500.0, 0.0)
	pl["pos"] = Vector2(cp["p"].x, cp["p"].z)
	pl["speed"] = 0.0
	for i in 600:
		t.step(DT, pl)
	var local := 0
	var fast := 0
	for a: Dictionary in t.vehicles:
		if a["alive"] and t.chains[int(a["chain"])].has("town"):
			local += 1
			fast += 1 if a["v"] * 3.6 > 40.0 else 0
	check(local >= 15 and fast == 0, "TRF 04 the town road has its own slower traffic (%d vehicles)" % local)
	t.set_density("off")
	for i in 30:
		t.step(DT, pl)
	check(t.count_alive() == 0 and world.boxes.is_empty(), "TRF 05 traffic can still be switched off, boxes included")
	# the same on the short map, where vehicles run from one end to the other
	var pm := RoadMap.new()
	pm.load_map(RoadMap.DIR)
	var t2 := Traffic.new()
	t2.setup(pm, 5, "high")
	var w2 := Collision.new()
	t2.attach_world(w2)
	var bad := 0
	var all := 0
	for i in 60 * 60:
		var q := t2._chain_point(t2.chains[0], 300.0 + 16.0 * i * DT, 0.0, int(t2.chains[0]["hint"]))
		pl["pos"] = Vector2(q["p"].x, q["p"].z)
		pl["speed"] = 16.0
		t2.step(DT, pl)
		if i % 30 == 0:
			var g := ghost_boxes(t2, w2)
			bad += g[0]
			all += g[1]
	check(bad == 0 and all > 0, "TRF 07 nor does the short map leave boxes behind (%d of %d)" % [bad, all])

func test_seasons() -> void:
	var bad: Array = []
	var names := {}
	for id: String in Look.regions()["order"]:
		var base: Dictionary = Look.regions()["regions"][id]
		if Season.dress(base, id, 2) != base:
			bad.append([id, "February"])
		for mo in range(1, 13):
			names[Season.name_of(id, mo)] = true
			var r := Season.dress(base, id, mo)
			for c: String in [r["cover"][1], r["soil"][1], r["haze"]] + (r["crops"] as Array):
				if not Color.html_is_valid(c):
					bad.append([id, mo, c])
			if float(r["cover"][2]) < 0.0 or float(r["cover"][2]) > 1.0 or (r["ground"] as Dictionary).is_empty():
				bad.append([id, mo, "amount"])
	check(bad.is_empty(), "SEA 01 fourteen regions have a sound look in every month %s" % str(bad.slice(0, 3)))
	check(names.has("Southwest monsoon") and names.has("Northeast monsoon") and names.has("Post-monsoon") and names.has("Winter") and names.has("Summer"), "SEA 02 the Indian seasons are there: %s" % ", ".join(PackedStringArray(names.keys())))
	var base: Dictionary = Look.regions()["regions"]["deccan_red"]
	var green := func(mo: int) -> float:
		var c := Color(String(Season.dress(base, "deccan_red", mo)["cover"][1]))
		return c.g - c.r
	check(green.call(7) > green.call(2) and green.call(4) < green.call(7), "SEA 03 the Deccan is greenest in the monsoon")
	check(Color(String(Season.dress(Look.regions()["regions"]["ladakh"], "ladakh", 1)["cover"][1])).v > 0.85 and Season.look_of("thar", 1) != "snow", "SEA 04 snow lies in Ladakh in January, not in Rajasthan")
	var w := Weather.new(7, 43)
	w.mist_k = 0.55
	check(w.mist(6.5 * 60.0) == 0.0 and w.mist(330.0 * 1440.0 + 390.0) > 0.1 and w.mist(330.0 * 1440.0 + 780.0) == 0.0, "SEA 05 mist comes on January mornings only and lifts by noon")
	check(float(w.at(330.0 * 1440.0 + 390.0)["visibility_m"]) < 400.0, "SEA 06 and shortens the view")

# A whole delivery: from Ajjenahalli to Yaliyuru, out of one bay, along the highway and into the other.
func test_drive() -> void:
	var r := new_run()
	var v := Vehicle.new(spec)
	v.world = Collision.new()
	park(r, v, "A")
	r.active = {}
	pick(r, func(o: Dictionary) -> bool: return String(o["to"]) == "B" and String(o["job"]) != "")
	if String(r.offer()["to"]) != "B":
		for d in range(2, 40):                                                 # a day on which the mill wants something
			r.clock.advance_action("rest/t%d" % d, 1440.0)
			if pick(r, func(o: Dictionary) -> bool: return String(o["to"]) == "B" and String(o["job"]) != ""):
				break
	r.park_timer = 9.0
	check(r.interact(v) and r.goal_depot() == "B", "DRV 01 loaded at the market: " + String(r.last_result["text"]))
	v.parked = false
	var a: Dictionary = r.sites["A"]
	var b: Dictionary = r.sites["B"]
	var ea: Dictionary = map.edges[int(a["edge"])]
	var along := (a["axis"] as Vector2).dot(v.forward_vec(v.yaw)) > 0.0
	var gps := Gps.new()
	var g0 := gps.update_yard(map, v.pos, v.yaw, r.apron_edge(v.pos), r.goal())
	check(String(g0["turn"]) == "uturn" and String(g0["text"]).begins_with("Turn round") and absf(float(g0["dist_m"]) - 7000.0) < 400.0, "DRV 00 the GPS knows the yard is the place to turn (%s)" % g0["text"])
	var way := map.route_after(int(a["edge"]), not along, String(b["approach_node"]))
	check(way["ok"], "DRV 02 there is a legal way back to the highway")
	var steps: Array = way["steps"]
	var eb: Dictionary = map.edges[int(b["edge"])]
	if int(steps[steps.size() - 1]["e"]) != int(b["edge"]):
		steps = steps + [{"e": int(b["edge"]), "fwd": String(eb["from"]) == String(b["approach_node"])}]
	var plan := map.drive_plan(steps)
	var pts: PackedVector3Array = plan["pts"]
	var rc: Vector2 = b["road_c"]
	var bay: Vector2 = b["bay"]["c"]
	# the path ends in the bay: it leaves the lane over the last 34 metres
	var end := 0
	for i in pts.size():
		if Vector2(pts[i].x, pts[i].z).distance_to(rc) < Vector2(pts[end].x, pts[end].z).distance_to(rc):
			end = i
	var out := {"pts": PackedVector3Array(), "kmh": PackedFloat32Array(), "edge": PackedInt32Array(), "fwd": PackedByteArray()}
	var hv: Vector2 = Vector2(pts[end].x - pts[end - 1].x, pts[end].z - pts[end - 1].z).normalized()
	# out of the yard: right about across the road, then back over to the left lane
	var h0 := v.forward_vec(v.yaw)
	var right := Vector2(-h0.y, h0.x)
	var from := v.pos - h0 * v.spec.ref_to_rear
	var y0 := map.terrain_h(v.pos.x, v.pos.y)
	for i in range(0, 25):
		var ang := PI * i / 24.0
		var q := from + right * (8.0 - 8.0 * cos(ang)) + h0 * 8.0 * sin(ang)
		out["pts"].append(Vector3(q.x, y0, q.y))
		out["kmh"].append(9.0)
		out["edge"].append(int(a["edge"]))
		out["fwd"].append(1)
	var first := 0                                                             # the plan starts at the far end of the depot's road
	for i in end:
		if Vector2(pts[i].x, pts[i].z).distance_to(from) < Vector2(pts[first].x, pts[first].z).distance_to(from):
			first = i
	for i in range(first, end):
		var q := Vector2(pts[i].x, pts[i].z)
		if q.distance_to(from) < 26.0:
			continue
		if q.distance_to(rc) < 40.0:
			break
		for k: String in out:
			out[k].append(plan[k][i])
	var last: Vector3 = out["pts"][out["pts"].size() - 1]
	var rear := bay - hv * (v.spec.ref_to_rear)
	for i in range(1, 41):
		var u := i / 40.0
		var q := Vector2(last.x, last.z)
		var fwd := lerpf(0.0, (rear - q).dot(hv), u)
		var side := (rear - q) - hv * (rear - q).dot(hv)
		q += hv * fwd + side * smoothstep(0.0, 0.62, u)
		out["pts"].append(Vector3(q.x, last.y, q.y))
		out["kmh"].append(14.0)
		out["edge"].append(int(b["edge"]))
		out["fwd"].append(1)
	var ap := Autodrive.new()
	ap.start(v, out, true)
	var t := 0.0
	var off := 0
	var stray := 0                                                             # off the paving away from the two yards
	var nan_seen := false
	var min0 := r.clock.minutes
	while not ap.done and t < 1200.0:
		var c := ap.command()
		var prev := v.pos
		var fuel := v.fuel_l
		v.step(DT, c["throttle"], c["brake"], c["steer"])
		var g := RoadGround.apply(map, v, false, 22.0, 0.0)
		if not bool(g["road"]) and not bool(g["apron"]):
			off += 1
			if v.pos.distance_to(a["road_c"]) > 60.0 and v.pos.distance_to(rc) > 60.0:
				stray += 1
		r.step(DT, v, prev, fuel)
		nan_seen = nan_seen or is_nan(v.pos.x)
		t += DT
	check(ap.done and not nan_seen and stray == 0, "DRV 03 the truck drove %.1f km in %.0f s and never left the road between the yards (%.1f s on the verge beside them, %.1f s elsewhere)" % [ap.length() / 1000.0, t, off * DT, stray * DT])
	v.speed = 0.0
	v.parked = true
	r.park_timer = 9.0
	var at := r.site_at(v)
	check(String(at.get("id", "")) == "B", "DRV 04 it stands in the mill's bay (%s, %.1f m from its middle)" % [String(at.get("id", "none")), v.pos.distance_to(bay)])
	var took := r.clock.minutes - min0
	check(took < float(r.contract.due_minutes if "due_minutes" in r.contract else 9999) and took > 30.0, "DRV 05 the trip took %.0f minutes of the working day" % took)
	var b0 := r.ledger.balance("driver")
	check(r.interact(v) and r.ledger.balance("driver") > b0, "DRV 06 delivered and paid: " + String(r.last_result["text"]))

func key(r, code: int) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = code
	r._unhandled_key_input(e)

func scene_park(r, id: String) -> void:
	park(r.job, r.veh, id)
	r.apply_ground()

func test_scene() -> void:
	Controls.install()
	var r = load("res://road.tscn").instantiate()
	r.save_path = "user://test_p4_save.json"               # never touch a player's real save
	r.auto_path = "user://test_p4_auto.json"
	root.add_child(r)
	r.set_physics_process(false)
	r.set_process(false)
	await process_frame
	check(r.job_error == "" and r.map_id == "nh48_sira_30km" and r.job.market != null, "SCN 01 the game opens on the 30 km map %s" % r.job_error)
	r.refresh(0.0)
	check(bool(r.gps_info.get("ok", false)), "SCN 02 the GPS leads to the first depot (%s)" % r.gps_info.get("text", ""))
	key(r, KEY_U)
	check(not r.office.visible, "SCN 03 the office stays shut on the road")
	scene_park(r, "A")
	key(r, KEY_U)
	check(r.office.visible, "SCN 04 U opens it in a depot bay")
	var pos: Vector2 = r.veh.pos
	key(r, KEY_DOWN)
	key(r, KEY_ENTER)
	check(r.job.offer_i == 1 and r.veh.pos == pos and r.veh.cargo_kg == 0, "SCN 05 its keys choose an order and do not reach the truck")
	key(r, KEY_RIGHT)
	key(r, KEY_RIGHT)
	check(r.office.page == 2, "SCN 06 the arrows turn the pages")
	key(r, KEY_U)
	check(not r.office.visible, "SCN 07 U closes it")
	r.job.ledger.post("test/money", "driver", 5000000, "TEST", "test money", 0)
	r.job.company.buy(r.job.market.spec_of("light_4x2_open"), true, r.job.ledger, 0)
	var big: float = r.art.truck_scale
	key(r, KEY_E)
	await process_frame
	check(r.job.mode == "owner" and r.veh.spec.id == "light_4x2_open", "SCN 08 E changes into the own truck")
	for e in r.job.drain_events():
		r._job_event(e)
	check(r.art.truck_scale < big and r.mirrors.truck == r.truck, "SCN 09 the smaller truck is on the road with its own mirrors (%.2f)" % r.art.truck_scale)
	r.refresh(0.016)
	key(r, KEY_K)
	r.veh.fuel_l = 1.0
	key(r, KEY_L)
	check(r.veh.fuel_l > 10.0 and r.job.mode == "owner" and r.job.company.trucks.size() == 1, "SCN 10 K and L save and restore the company")
	r.job.clock.minutes = 160.0 * 1440.0 + 600.0
	r.wx_minutes = -1.0e9
	r.update_weather()
	check(Look.month == 7 and Season.name_of(Look.region_id, Look.month) == "Southwest monsoon", "SCN 11 in July the land is green (%s)" % r.note)
	r.queue_free()
	await process_frame
	for f in ["user://test_p4_save.json", "user://test_p4_save.json.bak", "user://test_p4_auto.json", "user://test_p4_auto.json.bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	Look.month = 0
